import GameCore
import GameUI
import Testing

@Suite("GameUI Skeleton")
struct GameUITests {
  @Test("The model's default candidate looks are valid and distinct")
  func defaultLooksAreValid() {
    let model = MatchFlowModel()
    #expect(model.playerLook.isValid)
    #expect(model.opponentLook.isValid)
    #expect(model.playerLook != model.opponentLook)
  }
}
