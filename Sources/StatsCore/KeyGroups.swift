package enum KeyGroup: String, CaseIterable {
    case letters = "字母"
    case symbols = "数字和符号"
    case functions = "空格和功能键"

    package static func grouped(_ counts: [Int: Int]) -> [KeyGroup: [String: Int]] {
        var result: [KeyGroup: [String: Int]] = [:]
        for (code, count) in counts where count > 0 {
            let label = Keys.labels[code] ?? "#\(code)"
            let group: KeyGroup
            switch code {
            case 0...35, 37...47, 50, 93, 94:
                group = ("A"..."Z").contains(label) ? .letters : .symbols
            default:
                group = .functions
            }
            result[group, default: [:]][label, default: 0] += count
        }
        return result
    }
}
