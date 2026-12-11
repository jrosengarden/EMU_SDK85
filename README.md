> **SEE THE [PROJECT ADDENDUM](#project-addendum) AT THE BOTTOM OF THIS
> DOC... VERY IMPORTANT.**

# SDK85

A kind of replica of the [Intel SDK-85][sdk85-wiki] for iPadOS. The app uses
an Z80 emulator instead of 8085, so the original ROM required some few
changes: RIM/ SIM for reading/ writing serial data on the SID/ SOD pins of the
8085 have been replaced by IN 0xFF/ OUT 0xFF instructions. Masking interrupts
with RIM/ SIM are NOPed and 8085’s interrupts TRAP (4.5), RST 5.5 and RST 7.5
are handled by Z80’s NMI and INT. There is no support for RST 6.5. The changes
make the new monitor a few bytes larger than the old one's 2 kB and it's thus
_burned_ into a 4 kB ROM. The changes also affect the call addresses of the
monitor routines in the original monitor. The program examples on pages 6-4
ff. of the printed manual use these routines and must be adapted accordingly.
The values can be found in the file [sdk85.lst](Docs/sdk85.lst).

The original ROM was taken from the *SDK-85 User's Manual*
([PDF][manual-pdf]). A transcript of the relevant pages (67 - 93) had been
done with [AWS Textract](https://aws.amazon.com/textract/), followed by
numerous AWK scripts, and eventually manually edited. Though the assembler is
happy, overseen errors might still hide in the code.

[sdk85-wiki]: https://en.wikipedia.org/wiki/Intel_System_Development_Kit#SDK-85
[manual-pdf]: http://retro.hansotten.nl/uploads/sdk85/9800451B.pdf

### Usage

Swipe the main view left to enter the TTY monitor, and right to return to the
keyboard monitor. See user manual for the usage of either. Switching between
monitors yields CPU restart without preserving RAM. Long-tap PCB to load a
user program file with 8085 machine code at address currently displayed by
four leftmost digits in hex display.

**Note:** Always set SP with EXAM REG (e.g. 0x20C2) before using the GO and
SINGLE STEP commands. See user manual, p. 4-6.

**Working**
- GO command (run a program)
- SUBST MEM command (enter a program)
- EXAM REG command (examine/ set registers)
- SINGLE STEP command (debug a program)
- VECT INTR command (immediate RST 7.5)
- TTY monitor (rather simple implementation)

**Wanted**
- Improved 8279 (keyboard/ display interface)
- 8155 support (RAM, I/O ports and timer)

**Example (video)**
1. Set stack pointer (EXAM REG) to address 0x20C2
2. Enter program (SUBST MEM) at address 0x2000:
   1. `3E 42` — `MVI A,42H` — Load register A with 0x42.
   2. `CF` — `RST 1` — Jump to warm start routine.
3. Run programm (GO) at address 0x2000
4. Check value in register A (EXAM REG)

[Example video][video]

[video]: https://user-images.githubusercontent.com/16709212/191330797-6c84e86a-3d4a-4d4d-8560-75289ef487b6.mp4

### Tools
Apps used on iPad
- [Swift Playgrounds 4][sp4] (SP4)
- [Working Copy](https://workingcopyapp.com/) (WC)
- [Textastic](https://www.textasticapp.com/) (can handle files in *Swift
  Playgrounds* and *Working Copy* folders)
- [GitHub](https://apps.apple.com/us/app/github/id1477376905)
- [App Store Connect][connect] (Connect)
- [TestFlight](https://apps.apple.com/de/app/testflight/id899247664) (TF)
- [UniChar][unichar] (Unicode keyboard)

Apps used on Winos or Linos
- [8085 assembler](https://github.com/TomNisbet/asm85) (optional)
- [Cygwin](https://www.cygwin.com/) with development tools (to compile 8085
  assembler on Winos)

[sp4]: https://apps.apple.com/de/app/swift-playgrounds/id908519492
[connect]: https://apps.apple.com/de/app/app-store-connect/id1234793120
[unichar]: https://apps.apple.com/de/app/unichar-unicode-keyboard/id880811847

### Build
*(Original Swift Playgrounds instructions. For this fork, see the
[Project Addendum](#project-addendum).)*

- Create and open a new app in SP4
- Delete predefined `*.swift` files
- Copy Swift files (except `Package.swift`) from repository:
  - Get repository on iPad (Working Copy)
  - Copy Sources folder from WC to SP4 (Textastic)
- Add `additionalInfoPlistContentFilePath` and `resources` keys to
  `Package.swift` in new app
  - Lookup key templates in repository's `Package.swift`
- Add [Z80 emulator package](https://github.com/otabuzzman/z80)
- Add files from `Recources` folder in WC:
  - Add monitor program
  - Add background photo
  - Add key press/ release sound files

### Upload to TestFlight[^1]
*(Original Swift Playgrounds instructions; they do not apply to this fork.)*

- Close app in SP4
- Update `displayVersion` and `bundleVersion` in `Package.swift` (Textastic)

1. Upload app in SP4. Wait for email confirmation (<5 minutes)
   ![](Docs/img/sp4-upload-app.PNG)
2. Select app in Connect
   ![](Docs/img/connect-select-app.PNG)
3. Click _Build Activity_ in _TestFlight_ section
   ![](Docs/img/connect-select-testflight.PNG)
4. Select latest build
   ![](Docs/img/connect-select-build.PNG)
5. Set _Export Compliance Information_ (1)
   ![](Docs/img/connect-set-1.PNG)
6. Set _Export Compliance Information_ (2)
   ![](Docs/img/connect-set-2.PNG)
7. Save _Export Compliance Information_. Wait for email confirmation
   (<5 minutes)
   ![](Docs/img/connect-save.PNG)
8. Install app in TestFlight
   ![](Docs/img/testflight-install.PNG)

[^1]: [Apple Developer Program](https://developer.apple.com/programs/)
    subscription required ($).

### Which file for what
*(Paths updated for this fork's layout. Sound and font files live in
`EMU_SDK85/Resources/`; Swift files live in `EMU_SDK85/`.)*

- `Docs/Intel/SDK85.LST` — Monitor transcription (ISIS-II 8080/8085 MACRO
  ASSEMBLER).
- `Docs/Intel/SDK85.SRC` — Monitor assembler source (ISIS-II 8080/8085 MACRO
  ASSEMBLER) generated from SDK85.LST.
- `EMU_SDK85/Resources/sdk85-0000.bin` — Monitor ROM image made with 8085
  assembler (asm85).
- `Docs/Intel/SDK85-UM-9800451A-1977.pdf` — SDK-85 User's Manual, issue from
  '77.
- `Docs/Intel/SDK85-UM-9800451B-1980.pdf` — SDK-85 User's Manual, issue from
  '80.
- `Docs/Intel/SDK85.pdf` — Pages with monitor listing taken from SDK-85 User's
  Manual.
- `sdk85-keyprease.mp3` — Original SDK-85 key press/ release sounds.
- `sdk85-keypress.mp3` — Original SDK-85 key press sound.
- `sdk85-keyrelease.mp3` — Original SDK-85 key release sound.
- `vt100-keyprease-alpha.mp3` — Original ([YT][vt100-yt]) VT100 alpha key
  press/ release sound.
- `vt100-keyprease-enter.mp3` — Original VT100 enter key press/ release
  sound.
- `vt100-keyprease-space.mp3` — Original VT100 space key press/ release
  sound.
- `vt100-keypress-shift.mp3` — Original VT100 shift key press sound.
- `Info.plist` (root; was `Resources/FontInfo.plist`) — Additional property
  file for custom fonts.
- `Glass_TTY_VT220.ttf` — Glass TTY VT220 font file.
- `DECTerminalModern.ttf` — DEC Terminal Modern font file.
- `EMU_SDK85/Assets.xcassets/sdk85-pcb.imageset` — Photo of SDK-85 printed
  circuit board.
- `Sdk85.swift` — The main program.
- `IntIO.swift` — Interrupts and I/O ports abstraction for Z80 emulator. Glue
  code between Z80 emulator and SwiftUI.
- `I8279.swift` — 8279 keyboard/ display interface abstraction. Glue code
  between Z80 emulator and SwiftUI.
- `Pcb.swift` — SDK-85 PCB view with keyboard and display views.
- `Hexboard.swift` — SDK-85 hex keyboard view.
- `Display.swift` — SDK-85 display view.
- `Tty.swift` — Simple terminal view for TTY monitor usage.
- `Keyboard.swift` — SDK-85 terminal keyboard view.
- `Monitor.swift` — SDK-85 terminal monitor view.
- `BinFileLoader.swift` — File picker view to load custom MONITOR or user
  programs.
- `BarreledRectangle.swift` — A barrel-shaped rectangle.
- `TriangledRectangle.swift` — A double-crossed rectangle.
- `SevenSegmentDisplay.swift` — A single seven segment digit.
- `Sound.swift` — A simple sound file player.
- `Queue.swift` — A queue (FIFO) implementation.
- `BatterySaver.swift` — An overlay view to resume execution.
- `UserDefaults.swift` — Settings and app-wide default values.
- `EMU_SDK85/Resources/sdk85.asm` — Monitor assembler source (asm85)
  hand-crafted from SDK85.SRC. Bundled with the app so it can be studied
  in the Studio, along with the sample sources `demo.asm` and `r30.asm`
  and the instruction set test `8085_Test.asm`.
- `Docs/sdk85.lst` — Monitor assembler (asm85) listing.

[vt100-yt]: https://www.youtube.com/watch?v=QW_uu-B1kbg

### License
Copyright (c) 2022 Jürgen Schuck

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the „Software“), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED „AS IS“, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

#### SDK-85 System Design Kit User’s Manual
Copyright (c) 1978 Intel Corporation

Intel Corporation makes no warranty of any kind with regard to this material,
including, but not limited to, the implied warranties of merchantability and
fitness for a particular purpose. Intel Corporation assumes no responsibility
for any errors that may appear in this document. Intel Corporation makes no
commitment to update nor to keep current the information contained in this
document.

Intel Corporation assumes no responsibility for the use of any circuitry other
than circuitry embodied in an Intel product. No other circuit patent licenses
are implied.

Intel software products are copyrighted by and shall remain the property of
Intel Corporation. Use, duplication or disclosure is subject to restrictions
stated in Intel’s software license, or as defined in ASPR 7-104.9(a)(9).

No part of this document may be copied or reproduced in any form or by any
means without the prior written consent of Intel Corporation.

#### SDK-85 printed circuit board photo
[Photo][pcb-photo] by [Hans Otten](http://retro.hansotten.nl/contact/)
licensed under [CC BY-NC-SA 4.0][cc-by-nc-sa].

[pcb-photo]: http://retro.hansotten.nl/wp-content/uploads/2021/03/20210318_112214-scaled.jpg
[cc-by-nc-sa]: https://creativecommons.org/licenses/by-sa/4.0/deed.en

#### SDK-85 key press/ release sound files
Recordings kindly provided by
[Hans Otten](http://retro.hansotten.nl/contact/).

#### Z80 emulator package (referenced)
[License information](https://github.com/otabuzzman/z80#license) in
emulator’s repository.

#### Glass TTY VT220 font
Viacheslav Slavinsky

This is free and unencumbered software released into the public domain.

Anyone is free to copy, modify, publish, use, compile, sell, or
distribute this software, either in source code form or as a compiled
binary, for any purpose, commercial or non-commercial, and by any
means.

In jurisdictions that recognize copyright laws, the author or authors
of this software dedicate any and all copyright interest in the
software to the public domain. We make this dedication for the benefit
of the public at large and to the detriment of our heirs and
successors. We intend this dedication to be an overt act of
relinquishment in perpetuity of all present and future rights to this
software under copyright law.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
OTHER DEALINGS IN THE SOFTWARE.

For more information, please refer to <https://unlicense.org>

#### DEC Terminal Modern font
Copyright (c) 2015 Dan Mecklenburg Jr.

Free for personal use.

---

## Project Addendum

This repository is a fork of Jürgen Schuck's
[SDK85](https://github.com/otabuzzman/SDK85) app, used under its MIT licence.
Everything above this addendum is his original README; only its formatting and
file paths have been updated. This addendum describes what changed in the
fork, which is maintained by Jeff Rosengarden (December 2026).

### 1. Converted to a full Xcode project

The original is a Swift Playgrounds 4 app package, built on an iPad. This
fork is a normal Xcode 27 project (`EMU_SDK85.xcodeproj`), so it builds in
Xcode on the Mac like any other app. The Swift Playgrounds build and
TestFlight instructions above no longer apply.

- `Package.swift` is gone. Its settings now live in the Xcode project.
- The [z80](https://github.com/otabuzzman/z80) emulator package is added as a
  normal Swift Package dependency, with the same version range as the
  original (0.1.16 up to, but not including, 1.0.0).
- Custom fonts are declared in a root `Info.plist` (formerly
  `Resources/FontInfo.plist`), which Xcode merges into the generated plist.
- Bundle identifier `com.rosengarden.EMU-SDK85`. The app's display name is
  still `SDK85`.
- Deployment target is iOS 18 (the original targets iOS 17).

### 2. New project layout

- `EMU_SDK85/` — everything that goes into the app: Swift sources,
  `Resources/` (monitor ROM, the .asm sources of the monitor and sample
  programs, sounds, fonts, localizations),
  `Help Docs/` (the PDFs in the Help menu) and `Assets.xcassets`.
- `Docs/` — reference material that is NOT bundled into the app: the Intel
  manuals and monitor listings (`Docs/Intel/`), the asm85 listings, the
  README screenshots (`Docs/img/`) and the `Makefile`. The assembler
  sources themselves are bundled, in `EMU_SDK85/Resources/`.
- `README.md`, `LICENSE.txt` and `PRIVACY.md` stay at the root.

### 3. Runs on the Mac as well as iPad and iPhone

Mac Catalyst has been added as a destination, so the same project also
builds a native Mac app. Select **My Mac (Mac Catalyst)** to run it.

To get a standalone Mac app, build for Mac Catalyst and copy `EMU_SDK85.app`
out of the build folder (`Products/Debug-maccatalyst/`). A "Designed for
iPad" build will not launch outside Xcode if copied out this way.

### 4. Keypad and display now line up with the PCB photo

In the original, the live keypad and display were drawn at a fixed size on a
green panel in the corner. They only lined up with the keypad and display in
the PCB photo on one particular screen size; elsewhere the photo's own keys
and display showed beside or behind them.

The overlay has been rewritten to track the photo exactly:

- `Pcb.swift` works out the same scale and crop that the photo uses and
  places the display and keypad over the photo's own display and keys. The
  rectangles are measured in photo pixels in the `PcbPhoto` table.
- `Hexboard.swift` sizes its keys from the keypad's footprint, instead of
  using fixed 56- or 96-point keys.
- `Display.swift` fills the photo's display window and places each digit
  where the photo's digits are.

The result is correct at any window size and in both portrait and landscape.
It has been checked on the Mac and on an iPad Pro simulator.

### 5. Battery saver now defaults to "never"

The original suspends the emulator after 15 seconds without a key press and
shows a resume button. The default is now "never", so the emulator keeps
running. It can be changed in the in-app Settings (see 8).

### 6. Build settings

Three Xcode 27 template defaults have been removed because the original code
was not written for them: MainActor default actor isolation, approachable
concurrency, and member import visibility. The project builds in Swift 5
language mode, matching the original.

### 7. Help menu

A Help menu (Mac and iPad menu bar) and an on-screen Help button (all
devices) open the bundled PDFs: the emulator help, both editions of the
SDK-85 User's Manual and the monitor listing. The same menu shows the
current board speed and the credits, which replace the strip that used to
run across the top of the PCB view.

### 8. In-app Settings

The original kept its settings in a `Settings.bundle`, shown only in the
iOS Settings app, so the Mac had no way to change them. They now live in an
in-app Settings screen, opened by the gear button on every device and by
Settings... (Command-comma) in the Mac and iPad app menu. The stored keys
are unchanged. The developer trace switches have no UI; enable one with a
scheme launch argument such as `-traceOpcode YES` (Debug builds only).

### 9. Emulation speed

The CPU ran at well under 1 MHz because the trace hooks read a user default
on every memory fetch and opcode, even with tracing off. They are now only
installed when tracing is enabled, and the run loop no longer spawns a task
or hops between actors on every instruction. The emulator is now paced to a
CPU speed chosen in Settings: 3.072 MHz (a real SDK-85, the default), 6.144
MHz, 12.288 MHz or unthrottled.

### 10. Loading programs and monitor ROMs

The original loaded a program by a hidden long press on the PCB photo (to
the address on the display), and a custom monitor through a switch that
only acted at the next app launch. Both are replaced by a folder button (all
devices) and a File menu (Mac and iPad) with Load Program..., which asks for
the load address (pre-filled from the display), Load Monitor ROM... and
Restore Standard Monitor. Each opens the file picker at once, loads the
file and resets the board.

### 11. Known open items

- From the original "Wanted" list: improved 8279 emulation, and 8155 support
  (RAM, I/O ports and timer).
