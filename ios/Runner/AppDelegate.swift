import UIKit
import Flutter
import GoogleMaps   // ✅ เพิ่มบรรทัดนี้

@UIApplicationMain
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    // ✅ ใส่ API Key ตรงนี้
    GMSServices.provideAPIKey("AIzaSyA6yfKVWEZuUyA82mN7OTuN7DDpm8GmOkU")

    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
