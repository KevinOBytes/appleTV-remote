# DECISIONS007 — Programmatic `SwiftProtobuf` Messages & Synthesized Click Audio

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
Two implementation decisions arose while completing Phases 6–8 without adding external build-tool fragility:
1. Phase 8's AirPlay 2 / tunneled MRP decoder requires Protobuf wire decoding via `apple/swift-protobuf`, normally generated with an external `protoc` + `protoc-gen-swift` binary.
2. Phase 6's optional mechanical click feedback needs a crisp, zero-latency sound without shipping licensed external audio files.

## Decision
1. Implement the focused MRP wire subset (`MRPProtocolMessage`, `MRPSetStateMessage`, `MRPNowPlayingInfo`, `MRPClient`) as direct `SwiftProtobuf.Message` structs in `src/AppleTVCore/AirPlayMRP/MRPMessages.swift` — preserving 100% standard Protobuf binary compatibility while keeping builds completely free of external `protoc` binaries.
2. Synthesize a subtle 10 ms damped mechanical click PCM waveform directly in memory using `AVAudioEngine` / `AVAudioPlayerNode` (`FeedbackEngine.swift`), disabled by default and toggleable in Settings.

## Consequences
- **Positive:** Reproducible builds on any Mac with Xcode + Swift 6 (no Homebrew `protobuf` requirement); zero bundled audio asset licensing overhead.
- **Trade-off:** If a much broader MRP schema is ever needed later, switching to `.proto` codegen remains straightforward.
