# AMS Podcast Notes

A podcast player that keeps notes. One press while you listen keeps the last half minute: its words, the show, the episode, the time, and the sound bit to play again. For iPhone, iPad and Mac.

- `Core/` holds the rules (`swift test --package-path Core`), `App/Sources/Engine` the player and the note pipeline, `App/Sources/Screens` the pages. The project file is made with `xcodegen generate`.
- How the parts talk to each other: [Docs/INTERFACES.md](Docs/INTERFACES.md).
- Nothing real is in this repository: every example, test and picture uses invented shows, episodes and notes.
