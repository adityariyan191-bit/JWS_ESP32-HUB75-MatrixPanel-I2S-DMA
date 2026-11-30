---
name: git-build-release
description: >-
  Use before finishing any code change task to run all required build/test gates, update the Graphify knowledge graph, verify git staging hygiene, and commit changes to local Git.
---

# Git, Build Gate & Graphify Release Skill

## Steps
1. **Run Applicable Gates**:
   - Firmware changed: `pio run` (root)
   - Android changed: `flutter analyze --no-pub`, `flutter test --no-pub`, `flutter build apk --release` (with Java 21 JBR)
   - Web changed: `cd web_app && npm run build && npm test && npm run check:sync && npm run bundle`
2. **Verify Staging Cleanliness**:
   - Run `git status`. Never commit `.pio/`, `.cache/`, `.clangd`, `compile_commands.json`, `node_modules/`, `dist/`, `deploy-bundle/`, `Android_app/build/`, `*.apk`, `.dart_tool/`, or `*.tsbuildinfo`.
3. **Commit Locally (Conventional Commits)**:
   - Stage only relevant source/config/doc files and run `git commit -m "<type>(<scope>): <summary>"`.
   - Do NOT run `git push` unless explicitly instructed by the user.
4. **Keep Knowledge Graph Fresh**:
   - After commit, if `graphify-out/graph.json` exists, ensure post-commit hook or `graphify --update` updates `graphify-out/`.
