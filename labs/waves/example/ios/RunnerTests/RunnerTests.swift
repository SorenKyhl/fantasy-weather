import Foundation
import Testing

struct RunnerTests {
  @Test func allowsHighRefreshRates() {
    let key = "CADisableMinimumFrameDurationOnPhone"
    #expect(Bundle.main.object(forInfoDictionaryKey: key) as? Bool == true)
  }

  @Test func bundlesTheWaveProgram() throws {
    // The example can still crossfade with a missing shader. Catch that
    // packaging regression even if a basic launch test would succeed.
    let frameworks = try #require(Bundle.main.privateFrameworksURL)
    let directory = "App.framework/flutter_assets/packages/distortion_waves"
    let shader = frameworks.appendingPathComponent("\(directory)/shaders/wave.frag")
    let bytes = try Data(contentsOf: shader)
    #expect(!bytes.isEmpty)
  }
}
