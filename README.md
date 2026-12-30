# softcam

A smooth camera on the right stick for FFXI, like the one of FFXIV. Made for XI on Anything with a controller.
Version 1.4.1, by AndreWesleyPS.

<img src="docs/screenshots/softcam.jpg" alt="The options window of softcam" width="540">

## Install

Download the repository (**Code > Download ZIP**), and put the files in a folder named `softcam` inside `Ashita\addons\`. Then type `/addon load softcam`.

## Use
- Right stick: turns with acceleration and braking, and tilts further up and down than the game.
- `/softcam` opens the options window (D-pad chooses and changes, Cross toggles, Circle closes).
- `/softcam on | off | speed 150 | tilt 100 | smooth 1 | keep | invertx | inverty | status`
- `/softcam log` writes `config\addons\softcam\softcam-log.txt`, to report a problem.

The options are the same for every character (`config\addons\softcam\options.lua`).

## Good to know
- Cutscenes, talks with NPCs and first person are left to the game.
- With "Keep tilt" on, the height you chose stays, so the up and down of the game itself (mouse, keyboard) does
  not move the camera. Turn "Keep tilt" off or use `/softcam off`.
- Tested on XI on Anything only. Not tested on Ashita itself.
- The window uses the fonts of the Main Menu addon when it is installed, and the font of ImGui otherwise.

## Credits and license
- The signatures that detect cutscenes and the hidden interface are the ones of XIUI (GPL-3.0).

GPL-3.0-or-later. See `LICENSE`.
