import Foundation
import CoreFoundation

// 用内存中的 TIS 替身验证实际安装器，测试不会接触系统输入源。
final class FakeSource {
  let id: NSString
  var selected = false
  var selectable = true
  init(_ id: String) { self.id = id as NSString }
}
typealias TISInputSource = FakeSource
let noErr: Int32 = 0
let kTISPropertyInputSourceID = unsafeBitCast("id" as NSString, to: CFString.self)
let kTISPropertyInputSourceIsSelected = unsafeBitCast("selected" as NSString, to: CFString.self)
let kTISPropertyInputSourceIsSelectCapable = unsafeBitCast("selectable" as NSString, to: CFString.self)
struct Date: Comparable {
  static var now: Double = 0
  let value: Double
  init() { value = Self.now }
  init(_ value: Double) { self.value = value }
  func addingTimeInterval(_ amount: Double) -> Date { Date(value + amount) }
  static func < (a: Date, b: Date) -> Bool { a.value < b.value }
}
enum Thread {
  static func sleep(forTimeInterval amount: Double) { Date.now += amount }
}
enum SquirrelApp { static let appDir = URL(fileURLWithPath: "/nonexistent-test-app") }
var sources: [FakeSource] = []
var visible: [FakeSource] = []
var pending: FakeSource?
var enableStatus: Int32 = noErr
var selectStatus: Int32 = noErr
var propagationDelay = 0.0
var enableCalls = 0
var selectCalls = 0
func TISCreateInputSourceList(_ filter: CFDictionary?, _ all: Bool) -> Unmanaged<NSArray>! {
  if let source = pending, Date.now >= propagationDelay { visible = [source] }
  return .passRetained((all ? sources : visible) as NSArray)
}
func TISGetInputSourceProperty(_ source: FakeSource, _ key: CFString!) -> UnsafeMutableRawPointer? {
  if CFEqual(key, kTISPropertyInputSourceID) { return Unmanaged.passUnretained(source.id).toOpaque() }
  let value = CFEqual(key, kTISPropertyInputSourceIsSelected) ? source.selected : source.selectable
  return Unmanaged.passUnretained(value ? kCFBooleanTrue! : kCFBooleanFalse!).toOpaque()
}
func TISEnableInputSource(_ source: FakeSource) -> Int32 {
  enableCalls += 1
  if enableStatus == noErr { pending = source }
  return enableStatus
}
func TISSelectInputSource(_ source: FakeSource) -> Int32 { selectCalls += 1; return selectStatus }
func TISDisableInputSource(_ source: FakeSource) -> Int32 { fatalError("测试不应禁用输入源") }
@discardableResult func TISRegisterInputSource(_ url: CFURL) -> Int32 { fatalError("测试不应注册输入源") }
func TISCopyCurrentKeyboardInputSource() -> Unmanaged<FakeSource> { fatalError("测试不读取当前输入源") }

@main struct InstallerTests {
  static func reset() -> SquirrelInstaller {
    sources = [FakeSource(SquirrelInstaller.InputMode.primary.rawValue)]
    visible = []; pending = nil; enableStatus = noErr; selectStatus = noErr
    propagationDelay = 0; enableCalls = 0; selectCalls = 0; Date.now = 0
    return SquirrelInstaller()
  }
  static func main() {
    var installer = reset()
    assert(installer.enabledModes().isEmpty)
    assert(installer.enable() && enableCalls == 1)
    installer = reset(); sources = []
    assert(!installer.enable() && enableCalls == 0)
    installer = reset(); enableStatus = -50
    assert(!installer.enable() && Date.now == 0)
    installer = reset(); propagationDelay = 2
    assert(installer.enable() && Date.now >= 2)
    installer = reset(); propagationDelay = 120
    assert(!installer.enable() && Date.now == 60)
    installer = reset(); visible = [sources[0]]; sources[0].selected = true
    assert(installer.select() && selectCalls == 0)
    installer = reset(); visible = [sources[0]]; selectStatus = -50
    assert(!installer.select() && selectCalls == 1)
    installer = reset()
    assert(!installer.select() && enableCalls == 0)
    installer = reset(); propagationDelay = 1
    assert(installer.select(mode: .primary) && selectCalls == 1)
    installer = reset(); enableStatus = -50
    assert(!installer.select(mode: .primary) && selectCalls == 0)
    installer = reset(); visible = [sources[0]]; sources[0].selectable = false
    assert(!installer.select() && selectCalls == 0)
    installer = reset(); visible = [FakeSource(SquirrelInstaller.InputMode.hant.rawValue)]
    assert(installer.enable() && enableCalls == 0)
    assert(installer.select() && selectCalls == 0)
    print("PASS: 13 installer regression scenarios")
  }
}
