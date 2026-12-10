# Changes From Original SP4 Version

This emulator began as Jürgen Schuck's SDK85 app for Swift Playgrounds 4
(github.com/otabuzzman/SDK85, MIT License). Everything below has been
fixed, changed or added since it became a full Xcode project.

## Platforms and project

- Converted from a Swift Playgrounds 4 app package into a full Xcode 27
  project.
- Runs natively on the Mac (Mac Catalyst) as well as on iPad and iPhone.
- Requires iOS / iPadOS 17 or later, the same as the original. On iPads
  without a menu bar, the on-screen buttons give access to everything.

## Emulation speed

- The emulated 8085 now runs at full speed. The original ran at only
  0.25 to 0.6 MHz, because trace hooks looked up a setting on every memory
  fetch and every instruction, even with tracing switched off.
- The run loop no longer creates a task, or hops between threads, on every
  instruction.
- The CPU is paced to a selectable speed: 3.072 MHz (a real SDK-85, the
  default), 6.144 MHz, 12.288 MHz or unthrottled.
- Changing the speed takes effect at once, in either direction.
- The TTY terminal is no longer slow: the monitor sends serial output in
  software, so it now runs at the chosen CPU speed.
- Fixed a start-up race that could stop the CPU just after a reset.

## CPU fixes

- The 8085 rotate instructions RLC and RRC now rotate. They used to drop
  the bit shifted out instead of carrying it round to the other end, so
  any program using them got wrong results; for example, the TTY
  monitor's I command stored 11 22 33 as 01 02 03. The fix is in the
  emulator's own copy of the Z80 CPU core.
- The flags now behave as on an 8085, where the Z80 core differed: the
  parity flag after arithmetic (so JPE and JPO work after ADD, SUB, CMP,
  INR and DCR), INR and DCR leaving the carry alone (INR of FF also failed
  to set zero), DAA keeping a carry, and DAD changing only the carry.
- New sample program, cputest.asm: an 8085 instruction test that runs on
  the board and shows PASS, or Err and the number of the failing test.
  Samples added in an update now appear in an existing Samples folder.

## Board view

- The live keypad and display now sit exactly over the keypad and display
  in the PCB photo, at any window size and in portrait or landscape. The
  original lined up on one screen size only.
- The credit and MHz strip across the top of the board has been removed;
  both are now in the Help menu.
- On iPhone, the TTY text now starts below the status bar and Dynamic
  Island instead of underneath them.

## Loading programs and monitor ROMs

- New folder button on every device, and a File menu on Mac and iPad, with:
  - Load Program..., which accepts an Intel HEX (.hex) or a raw binary
    (.bin) file. A .hex file loads straight to the addresses inside it,
    even several separate blocks. A .bin file asks for the load address
    (pre-filled from the address shown on the display).
  - Restore Standard Monitor.
- A file whose data goes into the monitor ROM (0000-0FFF) asks what to
  do: Install as Monitor (erases the 4 kB ROM first and keeps the new
  monitor across app launches until Restore Standard Monitor), Load as
  Program (overwrites only those bytes, until the next launch), or Cancel.
  This replaces a separate Load Monitor ROM item, and works the same from
  the Project Navigator's Send to Emulator.
- Each choice opens the file picker straight away, loads the file and
  resets the board. No app restart is needed.
- Tap the ROM chip (8355) or the RAM chip (8155) in the photo to load a
  file.
- Clear messages for an invalid address, a program that does not fit in
  memory, a damaged .hex file, or monitor data outside the 4 kB ROM.
- Removed: the hidden long press on the photo, and the Load custom MONITOR
  switch that only acted at the next launch.
- Removed New Window from the Mac File menu: the board is a single machine.

## Sample programs

- The two sample programs, demo (at 2000, started with GO 203C) and r30
  (at 4000, started with GO 4000), now come as assembler source (.asm)
  instead of ready-made .bin files, along with the monitor source and an
  8085 instruction set test. They are in the Project Navigator's Samples
  project: assemble them there to get .bin or Intel HEX (.hex) files.
- Both now end with END and their start label (END MAIN, END START),
  with a comment explaining why: the Project Navigator reads it to show
  the GO address after Send to Emulator.
- Both have been slowed down so their messages can be read at the real
  SDK-85 speed of 3.072 MHz. demo now shows each message for about 0.3 s
  instead of 0.15 s. r30 blinks and scrolls about three times slower.

## Project Navigator (iPad and Mac)

- New Project Navigator: write, assemble and load your own 8085 programs
  without leaving the app. It is a page to the left of the board: swipe
  right from the board, tap the chip button, or choose Project Navigator
  (Command-0) in the File menu. It slides in over the board, following
  your finger. To go back, flick left anywhere on it except the editor
  text, or tap the chip button again. Tabs shrink to fit the width
  instead of scrolling. Right-click (or touch and hold) the chip
  button to open it as a separate window beside the board instead. On
  iPhone the button explains that it is available on iPad and Mac.
- New terminal button, above the chip button, slides to the TTY, as
  swiping left does. On their own page, the chip and terminal buttons
  slide back to the board. Moving to the Navigator page leaves the board
  running; only the TTY switches the board's control mode, as before.
- On the TTY page, a Mac keyboard or an iPad hardware keyboard types into
  the terminal, the same as the on-screen keys (letters sent as capitals,
  Control combinations, Return, Delete, Esc and Tab). Fast typing is
  queued so no character is lost.
- Send to Emulator slides back to the board, where a banner shows the
  loaded address range and, when the source names its start address on
  END, what to type: GO, address, EXEC.
- The assembler writes that start address into the .hex file (in the end
  record, as Intel's format allows), so loading a .hex from Load Program
  shows the same banner. A .bin holds only bytes, so it cannot.
- Settings > Projects Location shows where the projects are kept, with a
  folder button that opens it in Finder (Mac) or the Files app (iPad).
  Change Location... picks any folder and keeps the projects in an
  SDK85 Projects folder inside it; you choose whether to move the
  existing projects there or leave them, and the Samples project is
  always set up in the new folder. Use App Folder goes back to the
  default. On Mac the default app folder is hidden in the sandbox, so the
  first time the Navigator opens a one-time tip points to this setting.
- On Mac, Reveal in Finder in the Navigator context menus opens the
  folder in Finder.
- The sidebar always sits beside the editor, in portrait too, instead of
  covering the start of every line.
- On iPadOS 17 the keypad, the swipes and the TTY keys work again with the
  Project Navigator present.
- In a narrow window (Split View, Stage Manager or windowed apps) the
  board buttons move to the top left so they never cover the keypad, and
  back to the bottom left when the window is widened.
- The board buttons line up in a straight column on all iPhones.
- New Folder button at the top of the sidebar.
- A folder's context menu (right-click, or touch and hold) offers New
  File in that folder (.asm unless another extension is given; opens in
  a tab), Clean Folder, which removes everything except the .asm
  sources after asking, and Delete Folder, which asks first when the
  folder still holds files. The Samples folder cannot be deleted.
- Every file's context menu can remove it: Move to Trash on Mac
  (recoverable), Delete on iPad (asks first; iPad has no Trash for app
  files). An open tab for the file closes.
- Projects are folders in the app's Documents folder, which on iPad also
  appears in the Files app. A Samples project holds the monitor source,
  demo, r30, the instruction set test and the CPU test.
- Tabbed editor with line numbers: each open file keeps its own scroll
  position, cursor and undo. Lines do not wrap, keeping assembly columns
  and listings aligned; the editor scrolls sideways instead. A dot on a
  tab marks unsaved changes. Save (Command-S) and Assemble (Command-B)
  are in the File menu as well as on the toolbar.
- Assemble (Command-B, or the file's context menu) uses the app's own
  8085 assembler. The console lists errors and warnings; tap one to jump
  to its line. Settings > Assembler chooses which files are written:
  Intel HEX, listing and binary. A monitor (starting below 1000H) gets
  a full 4 kB ROM image as its binary.
- Send to Emulator (context menu on a .hex or .bin) loads the file into
  the board exactly as Load Program does, and the console shows the
  address to start it with GO.

## Help

- New Help menu (Mac and iPad menu bar) and Help button (every device).
- Bundled documents: SDK-85 Emulator Help, the SDK-85 User's Manual (1977
  and 1980 editions) and the SDK-85 Monitor v2.1 listing, shown with zoom
  and scrolling, and Find (magnifying glass or Command-F) with next and
  previous and every match highlighted. The 1980 manual, a scan with no
  text, now has a searchable text layer added by text recognition.
- On iPad and Mac each document opens in its own window, which can be
  moved, resized and kept beside the board while you work (Split View or
  Stage Manager on iPad). Zoom In, Zoom Out and Fit to Window buttons
  (Command-plus, Command-minus) sit beside Find.
- Show Selectable Areas outlines the tappable ROM and RAM chips (orange and
  cyan) and labels the buttons beside the board. Its setting is remembered
  between launches.
- On Mac, and on iPad with a mouse or trackpad, hovering over a button or
  a tappable chip shows a tooltip saying what it does.
- Current Board Speed shows the live CPU speed, measured over the last half
  second.
- Credits for the PCB photo and the original app. The licence link now
  matches the licence named (CC BY-NC-SA 4.0).

## Settings

- New in-app Settings on every device, opened by the gear button or by
  Settings... (Command-comma) on Mac and iPad. The original settings were
  only in the iOS Settings app and could not be reached on the Mac.
- Settings: CPU speed, battery saver, key clicks, TTY font and TTY colour,
  and (iPad and Mac) the assembler's output files.
- Changes take effect immediately.
- The battery saver now defaults to Never (the original suspended the
  board after 15 seconds), and choosing Never cancels a suspend already
  counting down.
- About shows the version and build, the acknowledgements and licences,
  and this list.
- The developer trace switches are no longer shown to users.

## Fixes under the hood

- The board now powers up with the user stack pointer at 20C2, the top of
  user RAM. Before, it pointed into the ROM, so a program that never set
  its own stack (such as r30) lost its subroutine return addresses and
  never got past its first routine. Programs that set SP themselves are
  unaffected.
- All compiler warnings fixed, including APIs deprecated in iOS 26.
- Key click sounds now play off the main thread, removing a risk of the
  app briefly freezing on a key press.
- TTY output is drawn in batches rather than a character at a time, so
  swiping away from the TTY while it is still printing slides smoothly
  instead of jumping.
- The Help and Load menus keep their item order on iPhone and iPad.
- The Help and other on-screen buttons stay clear of the keypad on iPhone.
