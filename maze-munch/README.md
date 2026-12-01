# Maze Munch

An original, independent neon maze-chase game for Friendly Git. Collect energy dots, evade sentinels, grab power dots, and clear increasingly fast levels. All visuals are drawn with Canvas; no third-party game assets or dependencies are used.

## Play
Open `index.html` in a modern browser, or serve this directory with any static HTTP server. Keyboard: arrows or WASD, Space to pause, R to restart. Mobile: swipe or use the direction buttons. Sound is optional, and best score is saved locally.

## Test
Run `npm test` with Node.js 20 or newer. Tests check maze connectivity, wall movement, turns, scoring, power dots, life loss, game over, level progression and enemy movement. No npm dependencies are needed.

## Deploy
Build the included Dockerfile for a standalone static deployment (port 8080). The Railway deployment of Friendly Git also provides a separate playable demonstration of this version. The private repository remains protected.

## Workflow
This repository is the first independent game project used to exercise Friendly Git's native repo creation, feature branch, pull request, merge and read-back checks. CI is defined under .gitea/workflows; workflow execution requires a configured runner.
