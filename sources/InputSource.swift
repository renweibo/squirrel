//
//  InputSource.swift
//  Squirrel
//
//  Created by Leo Liu on 5/10/24.
//

import Foundation
import InputMethodKit

final class SquirrelInstaller {
  enum InputMode: String, CaseIterable {
    static let primary = Self.hans
    case hans = "im.rime.inputmethod.Squirrel.Hans"
    case hant = "im.rime.inputmethod.Squirrel.Hant"
  }
  private lazy var inputSources: [String: TISInputSource] = {
    var inputSources = [String: TISInputSource]()
    var matchingSources = [InputMode: TISInputSource]()
    let sourceList = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
    for inputSource in sourceList {
      let sourceIDRef = TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceID)
      guard let sourceID = unsafeBitCast(sourceIDRef, to: CFString?.self) as String? else { continue }
      inputSources[sourceID] = inputSource
    }
    return inputSources
  }()

  func enabledModes() -> [InputMode] {
    // kTISPropertyInputSourceIsEnabled on an installed source reflects bundle metadata
    // (e.g. tsInputModeDefaultStateKey) rather than whether the user actually enabled the
    // source, so consult the user's visible (enabled) input source list instead.
    let visibleIDs = Set(visibleInputSourceIDs())
    return InputMode.allCases.filter { visibleIDs.contains($0.rawValue) }
  }

  private func visibleInputSourceIDs() -> [String] {
    guard let sourceList = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] else {
      return []
    }
    return sourceList.compactMap { inputSource -> String? in
      let sourceIDRef = TISGetInputSourceProperty(inputSource, kTISPropertyInputSourceID)
      return unsafeBitCast(sourceIDRef, to: CFString?.self) as String?
    }
  }

  func register() {
    let enabledInputModes = enabledModes()
    if !enabledInputModes.isEmpty {
      print("User already registered Squirrel method(s): \(enabledInputModes.map { $0.rawValue })")
      return
    }
    TISRegisterInputSource(SquirrelApp.appDir as CFURL)
    print("Registered input source from \(SquirrelApp.appDir)")
  }

  @discardableResult
  func enable(modes: [InputMode] = []) -> Bool {
    let enabledInputModes = enabledModes()
    if !enabledInputModes.isEmpty && modes.isEmpty {
      print("User already enabled Squirrel method(s): \(enabledInputModes.map { $0.rawValue })")
      // 保留用户手动启用的输入模式。
      return true
    }
    let modesToEnable = modes.isEmpty ? [.primary] : modes
    let sources = getInputSource(modes: modesToEnable)
    for mode in modesToEnable where !enabledInputModes.contains(mode) {
      guard let inputSource = sources[mode] else {
        print("Input source not found: \(mode.rawValue)")
        return false
      }
      let error = TISEnableInputSource(inputSource)
      print("Enable \(error == noErr ? "succeeds" : "fails") for input source: \(mode.rawValue)")
      guard error == noErr else { return false }
    }
    // Enabling an input source may take a while to propagate to the user's enabled source
    // list (delays of up to a minute were observed on macOS 26). Poll until the sources
    // show up so that a subsequent --select-input-source run does not race the update.
    return waitForEnabled(modesToEnable)
  }

  private func waitForEnabled(_ modes: [InputMode], timeout: TimeInterval = 60) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
      let enabled = Set(enabledModes())
      if modes.allSatisfy({ enabled.contains($0) }) {
        return true
      }
      Thread.sleep(forTimeInterval: 0.5)
    }
    print("Timed out waiting for these input sources to be enabled: \(modes.map { $0.rawValue })")
    return false
  }

  @discardableResult
  func select(mode: InputMode? = nil) -> Bool {
    let modeToSelect = mode ?? .primary
    let enabledInputModes = enabledModes()
    if !enabledInputModes.contains(modeToSelect) {
      guard mode != nil else {
        print("Default method not enabled yet: \(modeToSelect.rawValue)")
        // 仅启用其他模式时保留用户选择，与默认 enable 的行为一致。
        return !enabledInputModes.isEmpty
      }
      guard enable(modes: [modeToSelect]) else { return false }
    }
    guard let inputSource = getInputSource(modes: [modeToSelect])[modeToSelect] else {
      print("Input source not found: \(modeToSelect.rawValue)")
      return false
    }
    // 重复选择已激活的输入源应当成功，无需再次调用系统 API。
    if getBool(for: inputSource, key: kTISPropertyInputSourceIsSelected) == true {
      return true
    }
    guard getBool(for: inputSource, key: kTISPropertyInputSourceIsSelectCapable) == true else {
      print("Failed to select \(modeToSelect.rawValue)")
      return false
    }
    let error = TISSelectInputSource(inputSource)
    print("Selection \(error == noErr ? "succeeds" : "fails") for input source: \(modeToSelect.rawValue)")
    return error == noErr
  }

  static func currentInputSourceID() -> String? {
    let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    let idRef = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
    return unsafeBitCast(idRef, to: CFString?.self) as String?
  }

  func disable(modes: [InputMode] = []) {
    let modesToDisable = modes.isEmpty ? InputMode.allCases : modes
    let enabledInputModes = Set(enabledModes())
    for (mode, inputSource) in getInputSource(modes: modesToDisable) where enabledInputModes.contains(mode) {
      let error = TISDisableInputSource(inputSource)
      print("Disable \(error == noErr ? "succeeds" : "fails") for input source: \(mode.rawValue)")
    }
  }

  private func getInputSource(modes: [InputMode]) -> [InputMode: TISInputSource] {
    var matchingSources = [InputMode: TISInputSource]()
    for mode in modes {
      if let inputSource = inputSources[mode.rawValue] {
        matchingSources[mode] = inputSource
      }
    }
    return matchingSources
  }

  private func getBool(for inputSource: TISInputSource, key: CFString!) -> Bool? {
    let enabledRef = TISGetInputSourceProperty(inputSource, key)
    guard let enabled = unsafeBitCast(enabledRef, to: CFBoolean?.self) else { return nil }
    return CFBooleanGetValue(enabled)
  }
}
