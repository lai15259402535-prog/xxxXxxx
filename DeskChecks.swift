import Foundation

@main struct Checks {
    @MainActor static func main() throws {
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = Shelf300.temporary(url)
        let d = UserDefaults.standard
        for name in ["refs300","clients300","memory300"] { d.set(false, forKey: name) }
        let cards = [
            Card300(kind: .doc, title: "报价表", body: String(repeating: "旧款 ", count: 230) + "A100 单价 36"),
            Card300(kind: .doc, title: "报价表2", body: "A1000 单价 42"),
            Card300(kind: .doc, title: "过期", body: "A100 单价 88", enabled: false),
            Card300(kind: .client, title: "Ann", body: "专属资料"),
            Card300(kind: .note, title: "语言", body: "使用中文")
        ]
        precondition(store.save(cards))
        precondition(store.context("Ann A100").isEmpty)
        let answer = store.local("查知识库请给我A100的报价") ?? ""
        precondition(answer.contains("单价 36") && !answer.contains("单价 42") && !answer.contains("单价 88"))
        precondition(store.local("下一条") == nil)
        d.set(true, forKey: "refs300")
        precondition(!store.context("Ann A100").contains("专属资料"))
        d.set(true, forKey: "clients300")
        precondition(!store.context("Anna A100").contains("专属资料"))
        precondition(store.context("Ann A100").contains("专属资料"))
        d.set(true, forKey: "memory300")
        precondition(store.context("A100").contains("使用中文"))
        precondition(Shelf300.temporary(url).entries.count == 5)
        precondition(store.save([]))
        precondition(store.context("A100").isEmpty)
        print("Desk300 checks passed")
    }
}
