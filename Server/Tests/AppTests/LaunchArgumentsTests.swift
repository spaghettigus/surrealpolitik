import Testing

@testable import App

@Suite("Launch arguments")
struct LaunchArgumentsTests {
  @Test(
    "Only a serving run may take matches over or drain other servers",
    arguments: [
      ([], true), (["serve"], true), (["serve", "--port", "9000"], true),
      (["--port", "9000"], true),
      (["serve", "-H", "0.0.0.0"], true), (["migrate"], false), (["migrate", "--yes"], false),
      (["routes"], false), (["season-rollover"], false), (["--help"], false),
      (["serve", "--help"], false), (["-h"], false),
      (["serve", "--autocomplete"], false),
    ] as [([String], Bool)])
  func serving(_ arguments: [String], serves: Bool) {
    #expect(LaunchArguments.serves(arguments) == serves)
  }

  @Test("PORT names the port unless a flag does")
  func port() throws {
    #expect(try LaunchArguments.port(environment: nil, arguments: ["serve"]) == nil)
    #expect(try LaunchArguments.port(environment: "1", arguments: ["serve"]) == 1)
    #expect(try LaunchArguments.port(environment: "65535", arguments: []) == 65_535)
    for flag in [["--port", "9000"], ["-p", "9000"], ["--port=9000"]] {
      #expect(try LaunchArguments.port(environment: "8081", arguments: ["serve"] + flag) == nil)
    }
  }

  @Test(
    "A PORT that is no port stops the boot",
    arguments: ["", "0", "65536", "-1", "80a", "http"])
  func invalidPort(_ value: String) {
    #expect(throws: LaunchArguments.InvalidPort(value: value)) {
      try LaunchArguments.port(environment: value, arguments: ["serve"])
    }
  }
}
