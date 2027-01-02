# GameWire

The messages the app and the server exchange over WebSocket and HTTP, and the rules for what each
player may see. It depends only on `GameCore` and Foundation, and builds on macOS and Linux so both
ends encode and decode with the same code.

## Where things are

| File | What it holds |
|---|---|
| `WireProtocol` | The protocol version, `currentConsentVersion`, the close codes and the envelope around every socket message. |
| `ClientMessage`, `ServerMessage` | Every WebSocket message each side may send, by `type`. |
| `WirePayloads` | What the WebSocket messages carry, including optional stage names on `WireMatchSetup`. |
| `WireEnums` | Reasons, error codes, outcomes and the match phase. |
| `WireProjector` | Turns a `MatchState` into what one seat may see. `JoinQueueValidator` enforces strict quiz qualification for public queue, while `FriendChallengeRequestValidator` allows any known party for custom friend rounds. |
| `ElectionAndFriendModels` | Party election standings, party switching and six-character friend challenge HTTP DTOs, plus the optional `electionBanner` (`WireMatchSetup`) and `electionResult` (`MatchFinished`). |
| `HTTPModels` | Typed HTTP request and response DTOs for auth, account, consent, `LastMatchSummary`, `HTTPErrorResponse`, and `WireJSON`. |
| `PassModels` | Typed HTTP DTOs for Content Passes (`PassStatusResponse` with `itemMastery`, `WirePassEntitlement` with claimed ledgers and Vault Special offer window, `SetActivePassRequest`, `ClaimPassRewardsRequest`, `VerifyPurchaseRequest`). |
| `LeagueModels` | Typed HTTP response DTOs for seasonal badges, leaderboard, Hall of Fame, and the 4 meta reports. |
| `StatsAndModerationModels` | Typed HTTP and scouting DTOs for `WirePlayerReportCard` (10-match privacy guard), `WireRatingHistoryPoint`, `WireYourStatsResponse`, `WirePlayerProfileResponse`, and Apple Guideline 1.2 UGC report/block payloads. |

## The envelope

```json
{"protocolVersion":3,"matchId":null,"seq":1,"type":"leaveQueue","payload":{}}
```

- `seq` counts one connection's messages. The server numbers its own from 1, and names the client's
  `seq` in `clientSeq` when it answers one.
- `matchId` says which match a message is about. A client must send it with `submitMove`,
  `quitMatch` and `requestSnapshot`; the server refuses them with `notInMatch` if it is missing or
  is not the match being played.
- `payload` may be empty, null or left out for a message that carries nothing.

| Close code | Meaning |
|---|---|
| `4001` `roomMoved` | Reconnect now. |
| `4002` `serverDraining` | The server is stopping or cannot serve this now. Reconnect later. |
| `4003` `sessionReplaced` | The same player connected again. Do not reconnect. |
| `4004` `unauthorized` | The session has ended. Sign in again. |
| `4005` `protocolError` | The client broke the protocol. Do not retry. |

## HTTP models and JSON dates

- Auth, account, consent and last-match HTTP payloads live in `HTTPModels.swift`.
- `GameWire.currentConsentVersion` (`3`) pins the consent version shared by the server and the app (5-of-7 drawn topics, Political Party affiliation, and Rival Report Cards).
- Always encode and decode HTTP payloads with `WireJSON.makeEncoder()` and
  `WireJSON.makeDecoder()`, which configure `.iso8601` dates and `.withoutEscapingSlashes` so Vapor
  and iOS `URLSession` never disagree on date encoding.
- `HTTPErrorCode` decodes unknown codes to `.unknown(String)` just like socket enums, and uses camelCase raw values across all shipped codes.

## Old and new versions together

- A message `type`, phase or `WireEnums` value that this version does not know decodes to `.unknown`
  instead of failing, and is never swapped for a default.
- `WireQueueHoldReason` (on `QueueStatus.hold`, absent while pairing runs) reads a reason it does
  not know as `unknown`.
- Adding an optional field, a message type or a `WireEnums` value needs no new protocol version.
  Removing or renaming one, or changing what it means, does: raise `GameWire.protocolVersion`.
- Categories and ideologies are `GameCore` types with no `.unknown`. An older app cannot decode a
  new one, so adding one needs a new protocol version too.

## What a player may see

- Messages say "you" and "opponent" and never name a seat (`playerOne`/`playerTwo`). An optional
  opaque `opponentUserId` / `userId` may accompany human matches and league entries strictly to
  drive profile showcases and Apple Guideline 1.2 report/block endpoints (omitted for computer
  matches and deleted accounts).
- `opponentHasLocked` says that the opponent has picked. No field can hold what they picked until
  the turn has resolved.
- Only the personal and party bases for the scheduled categories are sent. The sitting-out categories stay on the server.
- No client message has a field for a user, a rating or a seed. The server takes those from the
  session.

## Adding to it

- A message: add the case and its payload, then a fixture, and handle it on both sides.
- A field a player should not see yet: leave it out of the payload. Do not send it and hide it.

## Testing

```bash
swift test --package-path Packages/GameWire
```

`WireGoldenFixturesTests` and `HTTPModelsTests` compare every socket and HTTP payload with exact
JSON. If a fixture fails, shipped apps would stop understanding the server: fix the code, or raise
the protocol version on purpose. `WireForwardCompatibilityTests` covers unknown values, and
`WirePrivacyAndProjectionTests` checks the exact keys sent and that a pending pick never leaks.
