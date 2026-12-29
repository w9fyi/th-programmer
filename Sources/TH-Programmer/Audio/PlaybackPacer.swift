// PlaybackPacer.swift — Decides when received sound is played

/// Voice frames come over the internet unevenly. This keeps about 120 ms of
/// sound in hand, so a late frame doesn't leave a gap.
struct PlaybackPacer {

    /// Frames of 20 ms kept in hand.
    static let framesInHand = 6
    /// Start anyway after this many ticks, for a station that sends less.
    private static let longestWait = 10
    /// This many ticks without sound means the station has stopped.
    private static let endOfOver = 15

    private var isWaiting = true
    private var ticks = 0

    /// Call every 20 ms.
    /// - Parameters:
    ///   - available: frames received and not yet handed to the player.
    ///   - queued: frames the player still has to play.
    /// - Returns: how many frames to hand to the player now.
    mutating func framesToPlay(available: Int, queued: Int) -> Int {
        if isWaiting {
            guard available > 0 else { ticks = 0; return 0 }
            ticks += 1
            guard available >= Self.framesInHand || ticks > Self.longestWait else { return 0 }
            isWaiting = false
            ticks = 0
            return min(available, Self.framesInHand)
        }
        guard available > 0 else {
            ticks += 1
            if ticks > Self.endOfOver {
                isWaiting = true
                ticks = 0
            }
            return 0
        }
        ticks = 0
        // Catch up when the player is running low.
        return available > 1 && queued + 1 < Self.framesInHand ? 2 : 1
    }
}
