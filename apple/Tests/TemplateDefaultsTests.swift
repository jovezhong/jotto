import Foundation
import Testing
@testable import Jotto

/// Templates saved by a jotto that only spoke English, read by one that
/// speaks two languages.
struct TemplateDefaultsTests {
    private func saved(_ name: String, _ instruction: String, _ content: SendTemplate.Content = .clean) -> SendTemplate {
        SendTemplate(name: name, instruction: instruction, content: content, format: .markdown)
    }

    @Test func anUntouchedBuiltInFollowsTheLanguage() {
        let todo = SendTemplates.builtIn[2]
        let read = SendTemplates.adoptingDefaults([saved(todo.name, todo.instruction)])[0]
        #expect(read.usesDefaultName == true)
        #expect(read.usesDefaultInstruction == true)
    }

    @Test func oneWithNoInstructionFollowsByNameAlone() {
        let read = SendTemplates.adoptingDefaults([saved("Just the transcript", "")])[0]
        #expect(read.usesDefaultName == true)
        #expect(read.usesDefaultInstruction == nil)
    }

    @Test func aRenamedOneStaysAsWritten() {
        let todo = SendTemplates.builtIn[2]
        let read = SendTemplates.adoptingDefaults([saved("For Linear", todo.instruction)])[0]
        #expect(read.usesDefaultName == nil)
        #expect(read.displayName == "For Linear")
    }

    @Test func aRewrittenInstructionStaysAsWritten() {
        let read = SendTemplates.adoptingDefaults([saved("To-dos for my agent", "Only mine.")])[0]
        #expect(read.usesDefaultName == nil)
        #expect(read.displayInstruction == "Only mine.")
    }

    @Test func whatWasAlreadyDecidedIsLeftAlone() {
        var mine = saved("Just the transcript", "")
        mine.usesDefaultInstruction = false
        let read = SendTemplates.adoptingDefaults([mine])[0]
        #expect(read.usesDefaultName == nil)
    }
}
