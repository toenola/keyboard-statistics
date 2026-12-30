func keyName(_ label: String) -> String {
    ["Space": "空格", "⌫": "删除", "⏎": "回车", "⇧": "Shift",
     "⌘": "Command", "⌥": "Option", "⌃": "Control"][label] ?? label
}

func isLetter(_ label: String) -> Bool {
    label.count == 1 && ("A"..."Z").contains(label)
}
