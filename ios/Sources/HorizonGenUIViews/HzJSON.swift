import Foundation

/// A JSON value as the views read it: list and object props, action arguments, written-back values. Objects keep
/// their key order (a tool call's arguments show in the order the agent wrote them). Integers equal the same number
/// (`.integer(1) == .number(1)`), like the A2UI package's `JSONValue`.
public enum HzJSON: Hashable, Sendable {
    case string(String)
    case number(Double)
    case integer(Int)
    case object(HzJSONObject)
    case array([HzJSON])
    case boolean(Bool)
    case null

    public static func == (lhs: HzJSON, rhs: HzJSON) -> Bool {
        switch (lhs, rhs) {
        case let (.string(a), .string(b)): return a.unicodeScalars.elementsEqual(b.unicodeScalars)
        case let (.number(a), .number(b)): return a == b
        case let (.integer(a), .integer(b)): return a == b
        case let (.number(a), .integer(b)): return a == Double(b)
        case let (.integer(a), .number(b)): return Double(a) == b
        case let (.object(a), .object(b)): return a == b
        case let (.array(a), .array(b)): return a == b
        case let (.boolean(a), .boolean(b)): return a == b
        case (.null, .null): return true
        default: return false
        }
    }

    /// Consistent with `==`: integers hash as the equal number, objects regardless of key order.
    public func hash(into hasher: inout Hasher) {
        switch self {
        case .string(let value): hasher.combine(0); hasher.combine(Array(value.unicodeScalars))
        case .number(let value): hasher.combine(1); hasher.combine(value)
        case .integer(let value): hasher.combine(1); hasher.combine(Double(value))
        case .object(let value): hasher.combine(2); hasher.combine(value)
        case .array(let value): hasher.combine(3); hasher.combine(value)
        case .boolean(let value): hasher.combine(4); hasher.combine(value)
        case .null: hasher.combine(5)
        }
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    /// `.number`, or `.integer` as a `Double`.
    public var doubleValue: Double? {
        switch self {
        case .number(let value): return value
        case .integer(let value): return Double(value)
        default: return nil
        }
    }

    /// `.integer`, or a whole `.number`.
    public var intValue: Int? {
        switch self {
        case .integer(let value): return value
        case .number(let value): return Int(exactly: value)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        if case .boolean(let value) = self { return value }
        return nil
    }

    public var arrayValue: [HzJSON]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: HzJSONObject? {
        if case .object(let value) = self { return value }
        return nil
    }

    public var dictionaryValue: [String: HzJSON]? {
        guard case .object(let value) = self else { return nil }
        return Dictionary(uniqueKeysWithValues: value.map { ($0.key, $0.value) })
    }

    /// An object member, or an array element by its decimal index (`"0"`).
    public subscript(key: String) -> HzJSON? {
        switch self {
        case .object(let object): return object[key]
        case .array(let items):
            guard let index = Int(key), index >= 0, index < items.count, key == String(index) else { return nil }
            return items[index]
        default: return nil
        }
    }
}

/// A JSON object: members in insertion order, keys unique. Equality ignores the order.
public struct HzJSONObject: Hashable, Sendable, Sequence, ExpressibleByDictionaryLiteral {
    public typealias Element = (key: String, value: HzJSON)

    private var members: [Element]

    public init() { members = [] }

    public init<S: Sequence>(uniqueKeysWithValues pairs: S) where S.Element == (String, HzJSON) {
        members = pairs.map { (key: $0.0, value: $0.1) }
    }

    public init(dictionaryLiteral elements: (String, HzJSON)...) {
        self.init(uniqueKeysWithValues: elements)
    }

    public var count: Int { members.count }
    public var isEmpty: Bool { members.isEmpty }
    public var keys: [String] { members.map(\.key) }
    public var values: [HzJSON] { members.map(\.value) }

    /// The member's value; setting nil removes it, setting a new key appends it.
    public subscript(key: String) -> HzJSON? {
        get { members.first { $0.key == key }?.value }
        set {
            let index = members.firstIndex { $0.key == key }
            switch (index, newValue) {
            case let (index?, value?): members[index].value = value
            case let (index?, nil): members.remove(at: index)
            case let (nil, value?): members.append((key: key, value: value))
            case (nil, nil): break
            }
        }
    }

    public func makeIterator() -> IndexingIterator<[Element]> { members.makeIterator() }

    public static func == (lhs: HzJSONObject, rhs: HzJSONObject) -> Bool {
        lhs.count == rhs.count && lhs.members.allSatisfy { rhs[$0.key] == $0.value }
    }

    public func hash(into hasher: inout Hasher) {
        var combined = 0
        for (key, value) in members {
            var pair = Hasher()
            pair.combine(key)
            pair.combine(value)
            combined ^= pair.finalize()
        }
        hasher.combine(combined)
    }
}

extension HzJSON: Encodable {
    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    /// Objects encode their members in order.
    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .object(let members):
            var container = encoder.container(keyedBy: Key.self)
            for (key, value) in members { try container.encode(value, forKey: Key(stringValue: key)) }
        case .string(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .number(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .integer(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .array(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .boolean(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .null:
            var container = encoder.singleValueContainer()
            try container.encodeNil()
        }
    }
}
