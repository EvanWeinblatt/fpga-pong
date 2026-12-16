# FPGA Pong

A two-player paddle game in SystemVerilog for the DE10-Lite (MAX 10). The 50 MHz board clock drives the game logic and a 25 MHz pixel-enable strobe for 640 × 480 VGA. The game updates once per frame. The renderer draws the paddles, ball, score, and title and game-over screens directly from the current game state.

- KEY1 starts play. KEY0 resets the game.
- SW1 and SW2 control player 1. SW8 and SW9 control player 2. SW5 freezes play.

## Original development

The first and final SystemVerilog source revisions are dated April 12, 2026. The [original RTL history](https://github.com/EvanWeinblatt/fpga-pong/commits/codex/original-fpga-rtl-history/) preserves their author and committer timestamps. The commits were imported from the classroom checkout with only the project's RTL, so their public commit IDs differ from the classroom originals.

## Build

Use Quartus Prime Lite with MAX 10 device support. Open `quartus/fpga-pong.qpf`, compile revision `fpga-pong`, and program the resulting `.sof` onto the DE10-Lite. Connect a VGA monitor to play.

The design is in [src/pong.sv](src/pong.sv). The Quartus directory contains the project settings, timing constraint, and board pin assignments.
