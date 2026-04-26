import Foundation

enum PEError: Error, LocalizedError {
    case invalidDOSSignature
    case invalidPESignature
    case sectionNotFound
    case resourceDirectoryNotFound
    case unsupportedFormat
    
    var errorDescription: String? {
        switch self {
        case .invalidDOSSignature: return "Invalid DOS Magic Header (Not an EXE)"
        case .invalidPESignature: return "Invalid PE Magic Header"
        case .sectionNotFound: return "Target section not found"
        case .resourceDirectoryNotFound: return "No resource directory found"
        case .unsupportedFormat: return "Unsupported binary format"
        }
    }
}

class PEParser {
    let data: Data
    
    struct Section {
        let name: String
        let virtualAddress: UInt32
        let virtualSize: UInt32
        let pointerToRawData: UInt32
        let sizeOfRawData: UInt32
    }
    
    init(data: Data) {
        self.data = data
    }
    
    private func readUInt8(at offset: Int) throws -> UInt8 {
        guard offset >= 0 && offset + 1 <= data.count else { throw PEError.unsupportedFormat }
        return data[offset]
    }
    
    private func readUInt16(at offset: Int) throws -> UInt16 {
        guard offset >= 0 && offset + 2 <= data.count else { throw PEError.unsupportedFormat }
        let val = data[offset..<offset+2].withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) }
        return UInt16(littleEndian: val)
    }
    
    private func readUInt32(at offset: Int) throws -> UInt32 {
        guard offset >= 0 && offset + 4 <= data.count else { throw PEError.unsupportedFormat }
        let val = data[offset..<offset+4].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        return UInt32(littleEndian: val)
    }
    
    private func readData(at offset: Int, length: Int) throws -> Data {
        guard offset >= 0 && length >= 0 && offset + length <= data.count else { throw PEError.unsupportedFormat }
        return data[offset..<offset+length]
    }
    
    struct GroupIconRef {
        let name: String?
        let id: Int?
        let rawOffset: Int
    }
    
    func extractIcoFiles() throws -> [(name: String, data: Data)] {
        let dosMagic = try readUInt16(at: 0)
        guard dosMagic == 0x5A4D else { throw PEError.invalidDOSSignature } // MZ
        
        let peOffset = Int(try readUInt32(at: 0x3C))
        guard peOffset > 0 && peOffset + 24 <= data.count else { throw PEError.invalidPESignature }
        
        let peSig = try readUInt32(at: peOffset)
        guard peSig == 0x00004550 else { throw PEError.invalidPESignature } // PE\0\0
        
        let numberOfSections = try readUInt16(at: peOffset + 6)
        let sizeOfOptionalHeader = try readUInt16(at: peOffset + 20)
        
        let optHeaderOffset = peOffset + 24
        let optMagic = try readUInt16(at: optHeaderOffset)
        
        let isPE32Plus = (optMagic == 0x020B)
        let dirOffset = optHeaderOffset + (isPE32Plus ? 112 : 96)
        
        let resDirRva = try readUInt32(at: dirOffset + 16)
        let resDirSize = try readUInt32(at: dirOffset + 20)
        
        guard resDirRva > 0 && resDirSize > 0 else {
            throw PEError.resourceDirectoryNotFound
        }
        
        let sectionsOffset = optHeaderOffset + Int(sizeOfOptionalHeader)
        var sections: [Section] = []
        for i in 0..<Int(numberOfSections) {
            let offset = sectionsOffset + i * 40
            let vSize = try readUInt32(at: offset + 8)
            let vAddr = try readUInt32(at: offset + 12)
            let rDataSize = try readUInt32(at: offset + 16)
            let ptrData = try readUInt32(at: offset + 20)
            sections.append(Section(name: "", virtualAddress: vAddr, virtualSize: vSize, pointerToRawData: ptrData, sizeOfRawData: rDataSize))
        }
        
        func rvaToOffset(_ rva: UInt32) throws -> Int {
            for sec in sections {
                if rva >= sec.virtualAddress && rva < sec.virtualAddress + sec.virtualSize {
                    return Int(rva - sec.virtualAddress + sec.pointerToRawData)
                }
            }
            throw PEError.sectionNotFound
        }
        
        let resRawOffset = try rvaToOffset(resDirRva)
        
        var groupIcons: [GroupIconRef] = []
        var iconDataMap: [Int: Data] = [:]
        
        func walkResourceNode(nodeOffset: Int, level: Int, currentType: Int?, currentId: Int?, currentName: String?) throws {
            let numNamed = try readUInt16(at: nodeOffset + 12)
            let numId = try readUInt16(at: nodeOffset + 14)
            let total = Int(numNamed + numId)
            
            for i in 0..<total {
                let entryOffset = nodeOffset + 16 + i * 8
                let nameOrId = try readUInt32(at: entryOffset)
                let dataOffset = try readUInt32(at: entryOffset + 4)
                
                var nextType = currentType
                var nextId = currentId
                var nextName = currentName
                
                if level == 0 {
                    nextType = Int(nameOrId & 0x7FFFFFFF)
                } else if level == 1 {
                    if (nameOrId & 0x80000000) != 0 {
                        let stringOffset = resRawOffset + Int(nameOrId & 0x7FFFFFFF)
                        let length = try readUInt16(at: stringOffset)
                        let stringData = try readData(at: stringOffset + 2, length: Int(length) * 2)
                        nextName = String(data: stringData, encoding: .utf16LittleEndian)
                    } else {
                        nextId = Int(nameOrId & 0x7FFFFFFF)
                    }
                }
                
                if (dataOffset & 0x80000000) != 0 {
                    let childOffset = resRawOffset + Int(dataOffset & 0x7FFFFFFF)
                    try walkResourceNode(nodeOffset: childOffset, level: level + 1, currentType: nextType, currentId: nextId, currentName: nextName)
                } else {
                    if let type = nextType {
                        if type == 14 || type == 3 {
                            let dataEntryOffset = resRawOffset + Int(dataOffset)
                            let dataRVA = try readUInt32(at: dataEntryOffset)
                            let dataSize = try readUInt32(at: dataEntryOffset + 4)
                            let dataRawOffset = try rvaToOffset(dataRVA)
                            let rawData = try readData(at: dataRawOffset, length: Int(dataSize))
                            
                            if type == 14 {
                                groupIcons.append(GroupIconRef(name: nextName, id: nextId, rawOffset: dataRawOffset))
                            } else if type == 3, let id = nextId {
                                iconDataMap[id] = rawData
                            }
                        }
                    }
                }
            }
        }
        
        try walkResourceNode(nodeOffset: resRawOffset, level: 0, currentType: nil, currentId: nil, currentName: nil)
        
        var icoFiles: [(name: String, data: Data)] = []
        
        for group in groupIcons {
            let idReserved = try readUInt16(at: group.rawOffset)
            let idType = try readUInt16(at: group.rawOffset + 2)
            let idCount = try readUInt16(at: group.rawOffset + 4)
            guard idReserved == 0 && idType == 1 && idCount > 0 else { continue }
            
            var icoData = Data()
            icoData.append(contentsOf: [0, 0, 1, 0, UInt8(idCount & 0xFF), UInt8((idCount >> 8) & 0xFF)])
            
            var imageOffset = 6 + Int(idCount) * 16
            var imagesData = Data()
            
            for i in 0..<Int(idCount) {
                let resDirOffset = group.rawOffset + 6 + i * 14
                let width = try readUInt8(at: resDirOffset)
                let height = try readUInt8(at: resDirOffset + 1)
                let colors = try readUInt8(at: resDirOffset + 2)
                let reserved = try readUInt8(at: resDirOffset + 3)
                let planes = try readUInt16(at: resDirOffset + 4)
                let bitCount = try readUInt16(at: resDirOffset + 6)
                let bytesInRes = try readUInt32(at: resDirOffset + 8)
                let iconId = Int(try readUInt16(at: resDirOffset + 12))
                
                icoData.append(width)
                icoData.append(height)
                icoData.append(colors)
                icoData.append(reserved)
                
                withUnsafeBytes(of: planes) { icoData.append(contentsOf: $0) }
                withUnsafeBytes(of: bitCount) { icoData.append(contentsOf: $0) }
                withUnsafeBytes(of: bytesInRes) { icoData.append(contentsOf: $0) }
                withUnsafeBytes(of: UInt32(imageOffset)) { icoData.append(contentsOf: $0) }
                
                if let raw = iconDataMap[iconId] {
                    imagesData.append(raw)
                }
                
                imageOffset += Int(bytesInRes)
            }
            
            icoData.append(imagesData)
            
            let baseName = group.name ?? (group.id != nil ? "\(group.id!)" : "icon")
            icoFiles.append((name: baseName, data: icoData))
        }
        
        return icoFiles
    }
}
