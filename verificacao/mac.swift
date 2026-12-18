import Foundation
import CryptoKit

enum Distribution {
    static let releases="https://github.com/brunorua0101/Encaixe-Atualizacoes/releases/"
    static let publisher="MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEdGGQ4a2DgIYof5P0VGU7QD5TaZZADvFijZY5LFQxeYbif+I2vvMEX+dbAX8gbjZO8kCVsfop5WmZBGeZDUvNVw=="
    struct Feed:Decodable {
        let version,sha256,signature:String
        var file:String{"Encaixe-Mac-"+version+".pkg"}
        func verify() throws {
            let parts=version.split(separator:".",omittingEmptySubsequences:false)
            guard parts.count==3,parts.allSatisfy({UInt16($0).map(String.init)==String($0)}),
                  sha256.count==64,let sig=Data(base64Encoded:signature) else{throw URLError(.badServerResponse)}
            let key=try P256.Signing.PublicKey(derRepresentation:Data(base64Encoded:publisher)!)
            guard key.isValidSignature(try .init(derRepresentation:sig),for:Data((file+"\n"+sha256).utf8)) else{throw URLError(.badServerResponse)}
        }
        func matches(_ data:Data)->Bool{
            SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()==sha256
        }
    }
    static func fetch(install:Bool) async throws -> (String,URL?) {
        let session=URLSession(configuration:.ephemeral)
        defer {session.finishTasksAndInvalidate()}
        let req=URLRequest(url:URL(string:releases+"latest/download/mac.json")!,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
        let (data,response)=try await session.data(for:req)
        guard (response as? HTTPURLResponse)?.statusCode==200,data.count<=8192 else{throw URLError(.badServerResponse)}
        let item=try JSONDecoder().decode(Feed.self,from:data)
        try item.verify()
        if !install{return (item.file,nil)}
        guard let installed=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String,
              item.version.compare(installed,options:.numeric) == .orderedDescending else{throw URLError(.badServerResponse)}
        let (pkg,res)=try await session.download(from:URL(string:releases+"download/v"+item.version+"/"+item.file)!)
        defer {try? FileManager.default.removeItem(at:pkg)}
        guard (res as? HTTPURLResponse)?.statusCode==200,try pkg.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0 < 180*1024*1024,
              try item.matches(Data(contentsOf:pkg,options:.mappedIfSafe)) else{throw URLError(.badServerResponse)}
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        let dest=dir.appendingPathComponent(item.file)
        try FileManager.default.moveItem(at:pkg,to:dest)
        return (item.file,dest)
    }
}

struct DiskStore {
    let directory: URL
    var main: URL { directory.appendingPathComponent("oficina.json") }
    var previous: URL { directory.appendingPathComponent("oficina-anterior.json") }
    static let maxBytes = 16 * 1024 * 1024

    static func checked(_ data: Data) throws -> Data {
        guard data.count <= maxBytes,
              let root = try JSONSerialization.jsonObject(with: data) as? [String:Any],
              root["format"] as? String == "Encaixe", root["schema"] as? Int == 1,
              root["data"] is [String:Any] else { throw CocoaError(.fileReadCorruptFile) }
        return data
    }
    func read() throws -> Data? {
        guard FileManager.default.fileExists(atPath: main.path) else { return nil }
        return try Self.checked(Data(contentsOf:main))
    }
    func loadForVersion(_ version:String) throws -> Data? {
        let marker=directory.appendingPathComponent("versao.txt")
        let current=try read()
        guard (try? String(contentsOf:marker,encoding:.utf8)) != version else{return current}
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        if let current {
            let url=directory.appendingPathComponent("antes-de-"+version+".json")
            if !FileManager.default.fileExists(atPath:url.path) {try current.write(to:url,options:.atomic)}
        }
        try version.write(to:marker,atomically:true,encoding:.utf8)
        return current
    }
    func store(_ text: String) throws {
        let data = try Self.checked(Data(text.utf8))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let old = try read() { try old.write(to: previous, options:.atomic) }
        try data.write(to:main,options:.atomic)
    }
}
let (file,_)=try await Distribution.fetch(install:false)
print(file)
let (data,response)=try await URLSession.shared.data(from:URL(string:Distribution.releases+"latest/download/mac.json")!)
let item=try JSONDecoder().decode(Distribution.Feed.self,from:data)
try item.verify()
let (pkg,_)=try await URLSession.shared.data(from:URL(string:Distribution.releases+"download/v"+item.version+"/"+item.file)!)
precondition(item.file==file && item.matches(pkg) && !item.matches(pkg+Data([1])))
print("Manifesto e instalador confirmados")
