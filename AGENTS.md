## Commit messages

Use a Conventional Commits title (`type(scope): short imperative description`). Prefer the title alone.
Add a brief summary when the title leaves the purpose or design unclear. Use bullets for distinct key changes.
For broad changes that need both, put the summary before the bullets.
Separate sections with a blank line. Start each bullet with `- ` at the beginning of the line.

## Verification

- Run `./test.sh` after changing Swift code. Plain `swift test` may not find the Testing framework.
- For rendering changes, compare output before and after. The star eye varies slightly between runs.
- Back performance claims with before/after measurements, and revert changes that do not help.

## Code

- Keep comments minimal. Explain why, not what.
- Reuse existing helpers before adding new ones.
- The pet stays on screen all day. Prioritize idle CPU and memory over settings-window speed.
- Do not hand-edit the generated `slime` and `blue-snail` assets. Edit the source artwork or generator,
  run `bash tools/artwork/prepare.sh`, and commit the output.

## Documentation

- Write READMEs in Korean with concise noun-style endings (`~임`, `~함`, `~가능`), not `~합니다`.
- Keep the root README to the app overview, structure, and conventions. Put character specs in
  `Characters/README.md` and tool usage in `tools/README.md`.
