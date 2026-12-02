# Maze Munch: Tent Takeover v2.0

An original Friendly Arcade game inspired by classic maze chases. Drive a striped event tent and collect stakes while escaping animated sledgehammers. All graphics are drawn by Canvas, with original shapes, lighting and particle effects.

## Play
Collect stakes (10 points), power ropes (50 points), and a timed supply crate (150 points plus a one-hit shield). Powered tents can catch hammers for combo bonuses. Press E or Shift, or tap Dash, to boost. Three connected layouts rotate as you advance: The Midway, Garden Party and Moonlight Festival. Hammers chase, anticipate turns, or patrol.

Arrows / WASD, touch direction controls, swipe, Space to pause, R to restart. Optional sound, saved best score and reduced-motion support.

## Test and deployment
Use Node.js 20+ and run npm test. The suite checks layout connectivity, movement, collisions, scoring, shield, dash, power rope, crate expiration and level progression. The public Railway service follows the private Friendly Git main branch and activates only versions that pass tests. The Dockerfile supports standalone builds. No database or npm dependencies.

Version 2 retains the game's history through a feature branch and pull request.
