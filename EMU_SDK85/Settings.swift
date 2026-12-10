import SwiftUI

// In-app settings, reached from the gear button on every device and from
// the app menu (Settings…, ⌘,) on Mac and iPad.
struct SettingsView: View {
    @AppStorage(SettingsKey.cpuClock) private var cpuClock = SettingsDefault.cpuClock
    @AppStorage(SettingsKey.watchdogInterval) private var watchdogInterval = SettingsDefault.watchdogInterval
    @AppStorage(SettingsKey.keyClick) private var keyClick = SettingsDefault.keyClick
    @AppStorage(SettingsKey.ttyFont) private var ttyFont = SettingsDefault.ttyFont
    @AppStorage(SettingsKey.ttyColor) private var ttyColor = SettingsDefault.ttyColor
    @AppStorage(SettingsKey.asmWriteHex) private var asmWriteHex = SettingsDefault.asmWriteHex
    @AppStorage(SettingsKey.asmWriteListing) private var asmWriteListing = SettingsDefault.asmWriteListing
    @AppStorage(SettingsKey.asmWriteBinary) private var asmWriteBinary = SettingsDefault.asmWriteBinary

    @Environment(\.dismiss) private var dismiss

    private var versionInfo: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("CPU speed", selection: $cpuClock) {
                        Text("3.072 MHz (real SDK-85)").tag(3_072_000.0)
                        Text("6.144 MHz").tag(6_144_000.0)
                        Text("12.288 MHz").tag(12_288_000.0)
                        Text("Unthrottled").tag(0.0)
                    }
                    Picker("Suspend emulation after", selection: $watchdogInterval) {
                        Text("15 seconds").tag(15.0)
                        Text("15 minutes").tag(900.0)
                        Text("Never").tag(-1.0)
                    }
                } header: {
                    Text("Emulation")
                } footer: {
                    Text("Suspending saves battery when the board is left idle.")
                }

                Section("Keypad") {
                    Toggle("Key clicks", isOn: $keyClick)
                }

                Section("TTY") {
                    Picker("Font", selection: $ttyFont) {
                        Text("Glass TTY VT220").tag("Glass_TTY_VT220")
                        Text("DEC Terminal Modern").tag("DEC Terminal Modern")
                    }
                    Picker("Font color", selection: $ttyColor) {
                        Text("Green").tag("Green")
                        Text("Amber").tag("Amber")
                    }
                }

                if Studio.isAvailable {
                    ProjectsLocationSection()
                    Section {
                        Toggle("Write Intel HEX (.hex)", isOn: $asmWriteHex)
                        Toggle("Write listing (.lst)", isOn: $asmWriteListing)
                        Toggle("Write binary (.bin)", isOn: $asmWriteBinary)
                    } header: {
                        Text("Assembler")
                    } footer: {
                        Text("Files written next to the source when it is "
                             + "assembled. Send to Emulator uses the .hex. A "
                             + "monitor (a program starting below 1000H) gets "
                             + "a full 4 kB ROM image .bin; any other program "
                             + "gets a .bin only when it occupies one "
                             + "continuous address range.")
                    }
                }

                Section("About") {
                    LabeledContent("Version (Build)", value: versionInfo)
                    NavigationLink("Acknowledgements") {
                        AcknowledgementsView()
                    }
                    NavigationLink("Changes From Original SP4 Version") {
                        MarkdownDocView(resource: "Changes From Original SP4 Version")
                            .navigationTitle("Changes")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct SettingsCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { HelpCenter.shared.sheet = .settings }
                .keyboardShortcut(",", modifiers: .command)
        }
    }
}

struct SettingsButton: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        Button {
            HelpCenter.shared.sheet = .settings
        } label: {
            Image(systemName: "gearshape.fill")
                .font(sizeClass == .compact ? .title2 : .title)
                .padding(sizeClass == .compact ? 4 : 6)
                .foregroundStyle(.black)
                .background(Circle().fill(.white))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
        .help("Settings")
    }
}

// Licence notices for third-party material bundled with the app.
struct AcknowledgementsView: View {
    var body: some View {
        ScrollView {
            Text(Self.text)
                .font(.footnote)
                .textSelection(.enabled)
                .padding()
        }
        .navigationTitle("Acknowledgements")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static let text = """
    Portions of this software utilize the following copyrighted materials, \
    the use of which is hereby acknowledged.

    Jürgen Schuck - (SDK85, the original app this emulator is based on)
    Copyright (c) 2022 Jürgen Schuck

    Permission is hereby granted, free of charge, to any person obtaining a \
    copy of this software and associated documentation files (the \
    "Software"), to deal in the Software without restriction, including \
    without limitation the rights to use, copy, modify, merge, publish, \
    distribute, sublicense, and/or sell copies of the Software, and to \
    permit persons to whom the Software is furnished to do so, subject to \
    the following conditions:

    The above copyright notice and this permission notice shall be included \
    in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS \
    OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF \
    MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. \
    IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY \
    CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, \
    TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE \
    SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

    Intel Corporation - (SDK-85 System Design Kit)
    Copyright © 1978, Intel Corporation

    Marco Cecconi - (z80)
    Copyright © 2015, Marco Cecconi

    Redistribution and use in source and binary forms, with or without \
    modification, are permitted provided that the following conditions are \
    met:

    Redistributions of source code must retain the above copyright notice, \
    this list of conditions and the following disclaimer.

    Redistributions in binary form must reproduce the above copyright \
    notice, this list of conditions and the following disclaimer in the \
    documentation and/or other materials provided with the distribution.

    Neither the name of the copyright holder nor the names of its \
    contributors may be used to endorse or promote products derived from \
    this software without specific prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS \
    "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT \
    LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A \
    PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT \
    HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, \
    SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED \
    TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR \
    PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF \
    LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING \
    NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS \
    SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

    Hans Otten - (SDK-85 printed circuit board photo)
    Copyright © 2021, Hans Otten
    Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International \
    Public License (CC BY-NC-SA 4.0). For more information, please refer to \
    <https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode>

    Hans Otten - (SDK-85 key press/release sound files)
    Copyright © 2022, Hans Otten
    Recordings kindly provided by copyright owner.

    Viacheslav Slavinsky - (GlassTTY: TrueType VT220 font)
    This is free and unencumbered software released into the public domain.

    Anyone is free to copy, modify, publish, use, compile, sell, or \
    distribute this software, either in source code form or as a compiled \
    binary, for any purpose, commercial or non-commercial, and by any means.

    In jurisdictions that recognize copyright laws, the author or authors \
    of this software dedicate any and all copyright interest in the \
    software to the public domain. We make this dedication for the benefit \
    of the public at large and to the detriment of our heirs and \
    successors. We intend this dedication to be an overt act of \
    relinquishment in perpetuity of all present and future rights to this \
    software under copyright law.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS \
    OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF \
    MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. \
    IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER \
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING \
    FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER \
    DEALINGS IN THE SOFTWARE.

    For more information, please refer to <https://unlicense.org>

    Dan Mecklenburg Jr. - (DEC Terminal Modern font)
    Copyright © 2015, Dan Mecklenburg Jr.
    Free for personal use.
    """
}

// Shows a bundled Markdown document. SwiftUI Text renders only inline
// Markdown, so headings, bullets and paragraphs are laid out here; text
// wrapped across lines in the file is joined back together.
struct MarkdownDocView: View {
    let resource: String

    private enum Block {
        case heading(Int, String)
        case bullet(Int, String)
        case paragraph(String)
    }

    private var blocks: [Block] {
        guard
            let url = Bundle.main.url(forResource: resource, withExtension: "md")
                ?? Bundle.main.url(forResource: resource, withExtension: "md", subdirectory: "Help Docs"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [.paragraph("Document not found.")] }

        var blocks: [Block] = []
        var previousBlank = true
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let indent = line.prefix(while: { $0 == " " }).count
            defer { previousBlank = trimmed.isEmpty }
            if trimmed.isEmpty {
                continue
            } else if trimmed.hasPrefix("#") {
                let level = trimmed.prefix(while: { $0 == "#" }).count
                blocks.append(.heading(level, trimmed.dropFirst(level).trimmingCharacters(in: .whitespaces)))
            } else if trimmed.hasPrefix("- ") {
                blocks.append(.bullet(indent / 2, String(trimmed.dropFirst(2))))
            } else if indent > 0, case .bullet(let level, let body)? = blocks.last {
                blocks[blocks.count - 1] = .bullet(level, body + " " + trimmed)
            } else if case .paragraph(let body)? = blocks.last, !previousBlank {
                blocks[blocks.count - 1] = .paragraph(body + " " + trimmed)
            } else {
                blocks.append(.paragraph(trimmed))
            }
        }
        return blocks
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    switch block {
                    case .heading(let level, let title):
                        Text(title)
                            .font(level == 1 ? .title2.bold() : .headline)
                            .padding(.top, level == 1 ? 0 : 8)
                    case .bullet(let level, let body):
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(level == 0 ? "•" : "◦")
                            Text(LocalizedStringKey(body))
                        }
                        .padding(.leading, CGFloat(level) * 20)
                    case .paragraph(let body):
                        Text(LocalizedStringKey(body))
                    }
                }
            }
            .font(.callout)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
    }
}
