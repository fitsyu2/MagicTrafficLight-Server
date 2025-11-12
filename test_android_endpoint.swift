#!/usr/bin/env swift

import Foundation

print("🚀 Starting Android RGBA HTTP POST Endpoint Tests")
print("============================================================")

// Create and run test instances directly since we can't import the module easily
let tests = H264WebSocketTests()

print("=== Android RGBA HTTP Tests ===")
tests.testAndroidRGBAUpload()
tests.testRGBAFrameValidation() 
tests.testAndroidUploadHeaders()
tests.testAndroidResponseFormat()

print("🎉 All Android RGBA tests completed!")