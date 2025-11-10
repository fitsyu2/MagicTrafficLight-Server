import Foundation

struct YUV420Frame {
    let width: UInt32
    let height: UInt32
    let yPlane: Data
    let uPlane: Data
    let vPlane: Data
    
    var totalSize: UInt32 {
        return UInt32(yPlane.count + uPlane.count + vPlane.count)
    }
}

class YUV420FileReader {
    private var fileHandle: FileHandle?
    private var frameSize: Int = 0
    private var width: UInt32 = 0
    private var height: UInt32 = 0
    private var currentFrameIndex: Int = 0
    
    func loadFile(from url: URL, width: UInt32, height: UInt32) throws {
        self.width = width
        self.height = height
        
        // Calculate frame size for YUV420 format
        let ySize = Int(width * height)
        let uvSize = Int((width / 2) * (height / 2))
        self.frameSize = ySize + uvSize + uvSize
        
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw YUV420FileError.fileNotFound
        }
        
        fileHandle = try FileHandle(forReadingFrom: url)
        currentFrameIndex = 0
    }
    
    func getNextFrame() -> YUV420Frame? {
        guard let fileHandle = fileHandle else {
            return nil
        }
        
        // Seek to current frame position
        let offset = UInt64(currentFrameIndex * frameSize)
        do {
            try fileHandle.seek(toOffset: offset)
        } catch {
            // If seek fails, we've reached the end - loop back to start
            currentFrameIndex = 0
            do {
                try fileHandle.seek(toOffset: 0)
            } catch {
                return nil
            }
        }
        
        // Read frame data
        guard let frameData = try? fileHandle.read(upToCount: frameSize),
              frameData.count == frameSize else {
            // End of file or incomplete frame - loop back to start
            currentFrameIndex = 0
            do {
                try fileHandle.seek(toOffset: 0)
                guard let frameData = try? fileHandle.read(upToCount: frameSize),
                      frameData.count == frameSize else {
                    return nil
                }
                return parseYUV420Frame(from: frameData)
            } catch {
                return nil
            }
        }
        
        currentFrameIndex += 1
        return parseYUV420Frame(from: frameData)
    }
    
    private func parseYUV420Frame(from data: Data) -> YUV420Frame? {
        let ySize = Int(width * height)
        let uvSize = Int((width / 2) * (height / 2))
        
        guard data.count >= ySize + uvSize + uvSize else {
            return nil
        }
        
        let yPlane = data.subdata(in: 0..<ySize)
        let uPlane = data.subdata(in: ySize..<(ySize + uvSize))
        let vPlane = data.subdata(in: (ySize + uvSize)..<(ySize + uvSize + uvSize))
        
        return YUV420Frame(
            width: width,
            height: height,
            yPlane: yPlane,
            uPlane: uPlane,
            vPlane: vPlane
        )
    }
    
    func reset() {
        currentFrameIndex = 0
        try? fileHandle?.seek(toOffset: 0)
    }
    
    func close() {
        try? fileHandle?.close()
        fileHandle = nil
    }
    
    deinit {
        close()
    }
}

enum YUV420FileError: Error {
    case fileNotFound
    case invalidFileFormat
    case readError
}