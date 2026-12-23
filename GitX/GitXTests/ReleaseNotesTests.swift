import Foundation
import Testing
@testable import GitX

struct ReleaseNotesTests {
    @Test func rendersReleaseSectionsAndPreservesInlineFormatting() throws {
        let notes = """
        # GitX v0.1.3

        本次更新支持 **Git Worktree**。

        ## ✨ 新增功能
        ### 🌳 工作树管理
        - 打开工作树
          - 查看 `HEAD`
        - 移动工作树

        ---

        [完整日志](https://github.com/zcnovice/GitX)
        """
        let blocks = ReleaseNoteBlock.parse(notes, version: "0.1.3")
        try #require(blocks.map(\.style) == [
            .paragraph, .heading(2), .heading(3), .item("•", depth: 0),
            .item("•", depth: 1), .item("•", depth: 0), .divider, .paragraph
        ])
        #expect(String(blocks[1].text.characters) == "✨ 新增功能")
        #expect(blocks[0].text.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
        #expect(blocks[4].text.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true })
        #expect(blocks[7].text.link?.host == "github.com")
    }

    @Test func handlesPlainTextAndEmptyNotes() throws {
        #expect(ReleaseNoteBlock.parse("  \r\n", version: "1").isEmpty)
        let plain = ReleaseNoteBlock.parse("第一行\r\n第二行\r\n第三行", version: "1")
        let first = try #require(plain.first)
        #expect(String(first.text.characters) == "第一行\n第二行\n第三行")
        let title = ReleaseNoteBlock.parse("# GitX v1", version: "1")
        #expect(title.first?.style == .heading(1))
    }

    @Test func keepsDescriptiveTitleAndCodeLiteral() throws {
        let notes = """
        # GitX v1 — Improvements
        1. Open
        2. Save

        > Tip

        ```sh
        # comment
        ```
        """
        let blocks = ReleaseNoteBlock.parse(notes, version: "1")
        #expect(blocks.map(\.style) == [.heading(1), .item("1.", depth: 0), .item("2.", depth: 0), .quote, .code])
        let code = try #require(blocks.last)
        #expect(String(code.text.characters).contains("# comment"))
    }
}
