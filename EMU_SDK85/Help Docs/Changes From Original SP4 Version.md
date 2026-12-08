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
  - Load Monitor ROM..., which replaces the whole 4 kB monitor ROM, from
    a .bin or a .hex file.
  - Restore Standard Monitor.
- A monitor ROM you load stays in place across app launches until you
  choose Restore Standard Monitor.
- Each choice opens the file picker straight away, loads the file and
  resets the board. No app restart is needed.
- Tap the ROM chip (8355) in the photo to load a monitor ROM, or the RAM
  chip (8155) to load a program.
- Clear messages for an invalid address, a program that does not fit in
  memory, a damaged .hex file, or a ROM file larger than 4 kB.
- Removed: the hidden long press on the photo, and the Load custom MONITOR
  switch that only acted at the next launch.
- Removed New Window from the Mac File menu: the board is a single machine.

## Sample programs

- The two sample programs, demo (at 2000, started with GO 203C) and r30
  (at 4000, started with GO 4000), now come as assembler source (.asm)
  instead of ready-made .bin files, along with the monitor source and an
  8085 instruction set test. Assemble them in the Studio to get .bin or
  Intel HEX (.hex) files.
- Both have been slowed down so their messages can be read at the real
  SDK-85 speed of 3.072 MHz. demo now shows each message for about 0.3 s
  instead of 0.15 s. r30 blinks and scrolls about three times slower.

## Help

- New Help menu (Mac and iPad menu bar) and Help button (every device).
- Bundled documents: SDK-85 Emulator Help, the SDK-85 User's Manual (1977
  and 1980 editions) and the SDK-85 Monitor v2.1 listing, shown with zoom
  and scrolling.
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
- Settings: CPU speed, battery saver, key clicks, TTY font and TTY colour.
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
- The Help and Load menus keep their item order on iPhone and iPad.
- The Help and other on-screen buttons stay clear of the keypad on iPhone.
