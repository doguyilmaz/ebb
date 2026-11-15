import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundLaunchParserTests: XCTestCase {
    func testDisabledSettingMatchesWholeQuotedKeyAndRequiresCompleteRecognizedOutput() throws {
        let label = "org.example.helper"
        for token in ["true", "disabled"] { XCTAssertEqual(try BackgroundLaunchParser.disabled(Data(("disabled services = {\n\"" + label + "\" => " + token + "\n}").utf8), label: label), true) }
        for token in ["false", "enabled"] { XCTAssertEqual(try BackgroundLaunchParser.disabled(Data(("\"" + label + "\" => " + token).utf8), label: label), false) }
        XCTAssertNil(try BackgroundLaunchParser.disabled(Data("disabled services = {}".utf8), label: label))
        XCTAssertNil(try BackgroundLaunchParser.disabled(Data("\"org.example.helper.extra\" => true".utf8), label: label))
        for text in ["", "disabled services = {", "\"org.example.helper\" => maybe", "\"org.example.helper\" => true\n\"org.example.helper\" => false", "unknown output", "disabled services = {\n\"org.example.helper\" => true\n}\nextra"] {
            XCTAssertThrowsError(try BackgroundLaunchParser.disabled(Data(text.utf8), label: label), text)
        }
        XCTAssertThrowsError(try BackgroundLaunchParser.disabled(Data([255]), label: label))
    }
    func testRegistrationParsesLegacyPropertyListsAndDoesNotTreatFailuresAsAbsent() throws {
        let definition = BackgroundDefinition(path: "/fixture/agent.plist", resolved: "/fixture/agent.plist", label: "org.example.helper", program: "/fixture/helper", disabled: false, binding: Data(), invocation: try BackgroundInvocation.read(["ProgramArguments": ["/fixture/helper"]]).digest)
        let legacy = #"{ "Label" = "org.example.helper"; "ProgramArguments" = ("/fixture/helper"); }"#
        XCTAssertNotNil(try BackgroundLaunchParser.registration(OwnedProcessOutput(status: 0, output: Data(legacy.utf8), diagnostic: ""), definition: definition))
        XCTAssertNil(try BackgroundLaunchParser.registration(OwnedProcessOutput(status: 113, output: Data(), diagnostic: ""), definition: definition))
        for status: Int32 in [1, 5, 17] { XCTAssertThrowsError(try BackgroundLaunchParser.registration(OwnedProcessOutput(status: status, output: Data(), diagnostic: "private output"), definition: definition)) }
        XCTAssertThrowsError(try BackgroundLaunchParser.registration(OwnedProcessOutput(status: 0, output: Data("not a property list".utf8), diagnostic: ""), definition: definition))
    }
}
