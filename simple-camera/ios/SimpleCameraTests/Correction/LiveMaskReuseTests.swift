import CoreMedia
import Testing

@testable import SimpleCamera

struct LiveMaskReuseTests {
  private func seconds(_ value: Double) -> CMTime {
    CMTime(seconds: value, preferredTimescale: 1000)
  }

  private func someMask() throws -> SkinMask {
    SkinMask(image: try halfMask(width: 4, height: 4))
  }

  @Test func firstFrameAsksForAMask() {
    var reuse = LiveMaskReuse()

    #expect(reuse.ticketIfDue(at: seconds(0)) != nil)
  }

  @Test func framesInsideTheIntervalReuseTheMask() {
    var reuse = LiveMaskReuse()
    _ = reuse.ticketIfDue(at: seconds(0))

    #expect(reuse.ticketIfDue(at: LiveMaskReuse.interval - seconds(0.001)) == nil)
    #expect(reuse.ticketIfDue(at: LiveMaskReuse.interval) != nil)
  }

  @Test func frameWithoutAFaceDropsTheMask() throws {
    var reuse = LiveMaskReuse()
    let firstAsked = reuse.ticketIfDue(at: seconds(0))
    let first = try #require(firstAsked)
    reuse.receive(try someMask(), ticket: first)
    let secondAsked = reuse.ticketIfDue(at: LiveMaskReuse.interval)
    let second = try #require(secondAsked)

    reuse.receive(nil, ticket: second)

    #expect(reuse.mask == nil)
  }

  /// The other camera's skin sits somewhere else, so its mask must not linger after a flip.
  @Test func flipDropsTheMaskAndAsksRightAway() throws {
    var reuse = LiveMaskReuse()
    let ticketAsked = reuse.ticketIfDue(at: seconds(0))
    let ticket = try #require(ticketAsked)
    reuse.receive(try someMask(), ticket: ticket)

    reuse.reset()

    #expect(reuse.mask == nil)
    #expect(reuse.ticketIfDue(at: seconds(0.001)) != nil)
  }

  @Test func maskAskedForBeforeAFlipIsIgnored() throws {
    var reuse = LiveMaskReuse()
    let ticketAsked = reuse.ticketIfDue(at: seconds(0))
    let ticket = try #require(ticketAsked)
    reuse.reset()

    reuse.receive(try someMask(), ticket: ticket)

    #expect(reuse.mask == nil)
  }
}
