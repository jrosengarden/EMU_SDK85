import AVFoundation

class Sound {
    // https://www.hackingwithswift.com/example-code/media/how-to-play-sounds-using-avaudioplayer
    private static var player: AVAudioPlayer?

    // AVAudioPlayer.play() activates the audio session, which can block.
    // Loading and playing on a private serial queue keeps key presses off
    // the main thread; `player` is only ever touched on this queue.
    private static let queue = DispatchQueue(label: "Sound", qos: .userInteractive)

    static func play(soundfile: String, volume: Float = 1) {
        queue.async {
            guard
                let path = Bundle.main.path(forResource: soundfile, ofType: nil),
                let player = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
            else { return }

            Self.player = player

            player.volume = volume
            player.play()
        }
    }
}
