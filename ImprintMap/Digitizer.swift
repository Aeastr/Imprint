import UIKit
import ObjectiveC.runtime

/// Read only events already delivered to this app. No event client, global
/// listener or retained pointers. The private accessors can vary across OSes.
@MainActor
final class Digitizer {
    static let shared = Digitizer()

    private typealias Event = UnsafeRawPointer
    private typealias GetType = @convention(c) (Event) -> UInt32
    private typealias GetInteger = @convention(c) (Event, UInt32) -> Int
    private typealias GetFloat = @convention(c) (Event, UInt32) -> Double
    private typealias GetChildren = @convention(c) (Event) -> Unmanaged<CFArray>?
    private let type: GetType
    private let integer: GetInteger
    private let value: GetFloat
    private let children: GetChildren

    private static let hidSelector = NSSelectorFromString("_hidEvent")
    private static let indexSelector = NSSelectorFromString("_pathIndex")
    private static let digitizer: UInt32 = 11
    private static let base = digitizer << 16

    private init?() {
        let framework = "/System/Library/Frameworks/IOKit.framework"
        guard let kit = dlopen(framework + "/IOKit", RTLD_LAZY | RTLD_LOCAL)
                ?? dlopen(framework + "/Versions/A/IOKit", RTLD_LAZY | RTLD_LOCAL) else { return nil }
        guard let type = dlsym(kit, "IOHIDEventGetType"),
              let integer = dlsym(kit, "IOHIDEventGetIntegerValue"),
              let value = dlsym(kit, "IOHIDEventGetFloatValue"),
              let children = dlsym(kit, "IOHIDEventGetChildren") else {
            dlclose(kit)
            return nil
        }
        // The singleton holds the image open for the lifetime of these functions.
        self.type = unsafeBitCast(type, to: GetType.self)
        self.integer = unsafeBitCast(integer, to: GetInteger.self)
        self.value = unsafeBitCast(value, to: GetFloat.self)
        self.children = unsafeBitCast(children, to: GetChildren.self)
    }

    func reading(for touch: UITouch, event: UIEvent?) -> DigitizerReading? {
        let index = pathIndex(touch)
        if let root = hidEvent(touch),
           let finger = match(root, index: index, belongsToTouch: true) {
            return read(finger)
        }
        // UIEvent describes the latest sample only. Never borrow its shape
        // for an earlier coalesced sample or match contacts by array order.
        guard let event, let index, let root = hidEvent(event),
              let finger = match(root, index: index, belongsToTouch: false) else { return nil }
        return read(finger)
    }

    private func match(_ root: Event, index: Int?, belongsToTouch: Bool) -> Event? {
        func isFinger(_ item: Event) -> Bool {
            guard type(item) == Self.digitizer else { return false }
            let kind = integer(item, Self.base + 4)
            return kind == 2 || kind == 0x22
        }
        if isFinger(root) {
            return belongsToTouch || integer(root, Self.base + 5) == index ? root : nil
        }
        guard let index, let array = children(root)?.takeUnretainedValue() else { return nil }
        var found: Event?
        for i in 0..<CFArrayGetCount(array) {
            guard let child = CFArrayGetValueAtIndex(array, i), isFinger(child),
                  integer(child, Self.base + 5) == index else { continue }
            guard found == nil else { return nil }
            found = child
        }
        return found
    }

    private func read(_ finger: Event) -> DigitizerReading? {
        func field(_ offset: UInt32) -> Double { value(finger, Self.base + offset) }
        let reading = DigitizerReading(major: field(20), minor: field(21), twist: field(12),
                                       quality: field(17), density: field(18),
                                       irregularity: field(19), accuracy: field(26))
        guard [reading.major, reading.minor, reading.twist, reading.quality, reading.density,
               reading.irregularity, reading.accuracy].allSatisfy(\.isFinite) else { return nil }
        return reading
    }

    private func hidEvent(_ object: NSObject) -> Event? {
        let selector = Self.hidSelector
        guard let method = class_getInstanceMethod(object_getClass(object), selector),
              method_getNumberOfArguments(method) == 2 else { return nil }
        let encoding = method_copyReturnType(method)
        defer { free(encoding) }
        let result = String(cString: encoding)
        guard result.hasPrefix("^{__IOHIDEvent=") || result == "^{__IOHIDEvent}" else { return nil }
        typealias Getter = @convention(c) (NSObject, Selector) -> Event?
        return unsafeBitCast(method_getImplementation(method), to: Getter.self)(object, selector)
    }

    private func pathIndex(_ touch: UITouch) -> Int? {
        let selector = Self.indexSelector
        guard let method = class_getInstanceMethod(object_getClass(touch), selector),
              method_getNumberOfArguments(method) == 2 else { return nil }
        let encoding = method_copyReturnType(method)
        defer { free(encoding) }
        let implementation = method_getImplementation(method)
        switch String(cString: encoding) {
        case "C":
            typealias Byte = @convention(c) (UITouch, Selector) -> UInt8
            return Int(unsafeBitCast(implementation, to: Byte.self)(touch, selector))
        case "I", "i":
            typealias Word = @convention(c) (UITouch, Selector) -> UInt32
            return Int(unsafeBitCast(implementation, to: Word.self)(touch, selector))
        case "Q", "q":
            typealias Long = @convention(c) (UITouch, Selector) -> Int
            return unsafeBitCast(implementation, to: Long.self)(touch, selector)
        default: return nil
        }
    }
}
