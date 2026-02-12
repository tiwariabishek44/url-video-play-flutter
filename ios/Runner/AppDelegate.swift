import Flutter
import UIKit
import Metal

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    
    // Setup GPU memory channel
    let controller = window?.rootViewController as! FlutterViewController
    let gpuMemoryChannel = FlutterMethodChannel(
      name: "video_play_url/gpu_memory",
      binaryMessenger: controller.binaryMessenger
    )
    
    gpuMemoryChannel.setMethodCallHandler { [weak self] (call, result) in
      switch call.method {
      case "getGpuMemory":
        result(self?.getGpuMemoryBytes() ?? 0)
      case "getTextureMemory":
        // On iOS, return same as GPU memory
        result(self?.getGpuMemoryBytes() ?? 0)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
  
  /**
   Get GPU memory usage via Metal framework.
   Uses MTLDevice.currentAllocatedSize to query GPU memory.
   */
  private func getGpuMemoryBytes() -> Int64 {
    guard let device = MTLCreateSystemDefaultDevice() else {
      return 0
    }
    
    // currentAllocatedSize returns bytes allocated by Metal
    if #available(iOS 13.0, *) {
      return Int64(device.currentAllocatedSize)
    } else {
      // Fallback for older iOS versions - use recommended working set
      return Int64(device.recommendedMaxWorkingSetSize)
    }
  }
}

