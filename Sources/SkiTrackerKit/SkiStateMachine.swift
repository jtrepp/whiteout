import Foundation

public struct SkiStateMachineConfig: Equatable, Sendable {
    public var trendWindowSeconds: TimeInterval = 15.0
    public var liftEnterRateMPS: Double = 0.40
    public var liftEnterDeltaMeters: Double = 5.5
    public var liftMaxSpeedMPS: Double = 8.5
    public var liftStopTimeoutSeconds: TimeInterval = 90.0
    public var runEnterRateMPS: Double = -0.50
    public var runEnterDeltaMeters: Double = -7.0
    public var runEnterMinSpeedMPS: Double = 2.0
    public var catTrackKeepAliveSpeedMPS: Double = 1.6
    public var runPauseTimeoutSeconds: TimeInterval = 35.0
    public var minSegmentVerticalMeters: Double = 18.0
    public var minSegmentDurationSeconds: TimeInterval = 20.0
    public var liftSnapDistanceMeters: Double = 55.0

    public init() {}
}

public struct SkiStateTransition: Equatable, Sendable {
    public var timestamp: Date
    public var from: SkiActivityState
    public var to: SkiActivityState
    public var reason: String
}

/// Deterministic Idle <-> Lift <-> Run state machine driven by barometer relative altitude trend,
/// GPS speed/altitude, hysteresis windows, and offline Stevens Pass lift-polyline snapping.
public final class SkiStateMachine {
    public let config: SkiStateMachineConfig
    public let matcher: SkiMapMatcher?

    public private(set) var state: SkiActivityState = .idle
    public private(set) var segments: [SkiSegment] = []
    public private(set) var transitions: [SkiStateTransition] = []
    public private(set) var allSamples: [SkiTelemetrySample] = []

    private var window: [SkiTelemetrySample] = []
    private var activeSegmentSamples: [SkiTelemetrySample] = []
    private var stationarySince: Date?

    public var dutyCycleMode: DutyCycleMode {
        state == .run ? .highAccuracyRun : .coarseLiftOrIdle
    }

    public var currentRunCount: Int { segments.filter { $0.kind == .run }.count + (state == .run ? 1 : 0) }
    public var currentVerticalMeters: Double {
        let closed = segments.filter { $0.kind == .run }.reduce(0.0) { $0 + $1.verticalMeters }
        if state == .run {
            return closed + max(0, segmentVerticalDrop(activeSegmentSamples))
        }
        return closed
    }

    public init(config: SkiStateMachineConfig = SkiStateMachineConfig(), matcher: SkiMapMatcher? = nil) {
        self.config = config
        self.matcher = matcher
    }

    @discardableResult
    public func ingest(_ sample: SkiTelemetrySample) -> SkiActivityState {
        if sample.horizontalAccuracy > 80 { return state }
        if let last = allSamples.last, sample.timestamp < last.timestamp { return state }

        allSamples.append(sample)
        window.append(sample)
        let cutoff = sample.timestamp.addingTimeInterval(-config.trendWindowSeconds)
        while window.count > 2 && window[1].timestamp <= cutoff {
            window.removeFirst()
        }

        if state != .idle {
            activeSegmentSamples.append(sample)
        }

        let (deltaAlt, vertRate) = verticalTrend()
        let speed = max(0, sample.speedMetersPerSecond)
        let nearLift = matcher?.nearestLift(to: sample.coordinate, maxDistanceMeters: config.liftSnapDistanceMeters) != nil

        let isAscending = vertRate >= config.liftEnterRateMPS
            && deltaAlt >= config.liftEnterDeltaMeters
            && speed <= config.liftMaxSpeedMPS
            && (nearLift || matcher == nil || deltaAlt >= config.liftEnterDeltaMeters * 1.8)

        let isDescending = vertRate <= config.runEnterRateMPS
            && deltaAlt <= config.runEnterDeltaMeters
            && speed >= config.runEnterMinSpeedMPS

        switch state {
        case .idle:
            stationarySince = nil
            if isDescending {
                transition(to: .run, at: sample.timestamp, reason: "sustained descent", seedSample: sample)
            } else if isAscending {
                transition(to: .lift, at: sample.timestamp, reason: nearLift ? "lift ascent (snapped)" : "sustained ascent", seedSample: sample)
            }

        case .lift:
            if isDescending {
                closeActiveSegment()
                stationarySince = nil
                transition(to: .run, at: sample.timestamp, reason: "lift top -> run descent", seedSample: sample)
            } else if vertRate >= 0.15 || speed >= 1.2 {
                stationarySince = nil
            } else {
                if stationarySince == nil { stationarySince = sample.timestamp }
                if let since = stationarySince,
                   sample.timestamp.timeIntervalSince(since) >= config.liftStopTimeoutSeconds {
                    closeActiveSegment()
                    stationarySince = nil
                    transition(to: .idle, at: sample.timestamp, reason: "lift stop timeout", seedSample: nil)
                }
            }

        case .run:
            if isAscending {
                closeActiveSegment()
                stationarySince = nil
                transition(to: .lift, at: sample.timestamp, reason: nearLift ? "run bottom -> lift (snapped)" : "run bottom -> ascent", seedSample: sample)
            } else if speed >= config.catTrackKeepAliveSpeedMPS || vertRate <= -0.25 {
                stationarySince = nil
            } else {
                if stationarySince == nil { stationarySince = sample.timestamp }
                if let since = stationarySince,
                   sample.timestamp.timeIntervalSince(since) >= config.runPauseTimeoutSeconds {
                    closeActiveSegment()
                    stationarySince = nil
                    transition(to: .idle, at: sample.timestamp, reason: "run stationary timeout", seedSample: nil)
                }
            }
        }

        return state
    }

    public func finishSession(resortName: String = "Stevens Pass", heartRateSamples: [SkiHeartRateSample] = [], activeCalories: Double? = nil, recordedWithWatch: Bool = false) -> SkiSessionSummary {
        if state != .idle {
            closeActiveSegment()
            if let last = allSamples.last {
                transitions.append(SkiStateTransition(timestamp: last.timestamp, from: state, to: .idle, reason: "session finished"))
            }
            state = .idle
        }
        let start = allSamples.first?.timestamp ?? Date()
        let end = allSamples.last?.timestamp ?? start
        return SkiSessionSummary(
            startedAt: start,
            endedAt: end,
            resortName: resortName,
            segments: segments,
            samples: allSamples,
            heartRateSamples: heartRateSamples,
            activeCalories: activeCalories,
            recordedWithWatch: recordedWithWatch
        )
    }

    private func transition(to next: SkiActivityState, at time: Date, reason: String, seedSample: SkiTelemetrySample?) {
        guard next != state else { return }
        transitions.append(SkiStateTransition(timestamp: time, from: state, to: next, reason: reason))
        state = next
        if next != .idle {
            let backfillStart = time.addingTimeInterval(-min(config.trendWindowSeconds * 0.6, 10.0))
            let seeds = window.filter { $0.timestamp >= backfillStart }
            activeSegmentSamples = seeds.isEmpty ? (seedSample.map { [$0] } ?? []) : seeds
        } else {
            activeSegmentSamples = []
        }
    }

    private func verticalTrend() -> (deltaMeters: Double, rateMPS: Double) {
        guard let first = window.first, let last = window.last else { return (0, 0) }
        let dt = last.timestamp.timeIntervalSince(first.timestamp)
        guard dt >= 4.0 else { return (0, 0) }
        let delta: Double
        if let b0 = first.relativeBaroMeters, let b1 = last.relativeBaroMeters {
            delta = b1 - b0
        } else {
            delta = last.altitudeMeters - first.altitudeMeters
        }
        return (delta, delta / dt)
    }

    private func closeActiveSegment() {
        guard state == .lift || state == .run, activeSegmentSamples.count >= 2 else {
            activeSegmentSamples = []
            return
        }
        let samples = activeSegmentSamples
        let start = samples.first!.timestamp
        let end = samples.last!.timestamp
        let duration = end.timeIntervalSince(start)
        let baseVertical = state == .lift ? segmentVerticalGain(samples) : segmentVerticalDrop(samples)
        guard duration >= config.minSegmentDurationSeconds,
              baseVertical >= config.minSegmentVerticalMeters else {
            activeSegmentSamples = []
            return
        }
        var vertical = baseVertical
        var metricSamples = samples
        if state == .run, samples.first?.relativeBaroMeters == nil {
            let extended = extendedRunSamples(samples)
            if extended.count >= 2 {
                metricSamples = extended
                let eles = extended.map { $0.repairedAltitudeMeters ?? $0.altitudeMeters }
                if let hi = eles.max(), let lo = eles.min() {
                    vertical = max(vertical, hi - lo)
                }
            }
        }


        var distance = 0.0
        var maxSpeed = 0.0
        var coords: [SkiCoordinate] = []
        coords.reserveCapacity(samples.count)
        let distanceSamples = (state == .run && samples.first?.relativeBaroMeters == nil)
            ? extendedRunSamples(samples, forDistance: true)
            : samples
        for i in 0..<samples.count {
            coords.append(samples[i].coordinate)
        }
        for i in 0..<distanceSamples.count {
            if distanceSamples[i].speedMetersPerSecond > maxSpeed {
                maxSpeed = distanceSamples[i].speedMetersPerSecond
            }
            if i > 0 {
                distance += SkiMapMatcher.distanceMeters(distanceSamples[i - 1].coordinate, distanceSamples[i].coordinate)
            }
        }

        let matchKind: SkiFeatureKind = state == .lift ? .lift : .run
        let matched = matcher?.matchSegment(coordinates: coords, kind: matchKind)

        let segment = SkiSegment(
            kind: state,
            startDate: start,
            endDate: end,
            verticalMeters: vertical,
            distanceMeters: distance,
            maxSpeedMPS: maxSpeed,
            matchedName: matched?.feature.name,
            matchedDifficulty: matched?.feature.difficulty,
            coordinates: coords
        )
        segments.append(segment)
        activeSegmentSamples = []
    }


    /// Extends a GPS-only run backward to the local elevation peak and forward through the slow finish,
    /// stopping when elevation starts climbing again (the next lift) or after a long stop.
    private func extendedRunSamples(_ samples: [SkiTelemetrySample], forDistance: Bool = false) -> [SkiTelemetrySample] {
        guard let start = samples.first?.timestamp, let end = samples.last?.timestamp,
              let startIdx = allSamples.firstIndex(where: { $0.timestamp == start }),
              let endIdx = allSamples.lastIndex(where: { $0.timestamp == end }) else { return samples }
        func ele(_ s: SkiTelemetrySample) -> Double { s.repairedAltitudeMeters ?? s.altitudeMeters }
        var lo = startIdx
        var peak = ele(allSamples[startIdx])
        var i = startIdx
        while i > 0 && !forDistance {
            let prev = allSamples[i - 1]
            if start.timeIntervalSince(prev.timestamp) > 90 { break }
            if ele(prev) + 1 < peak - 12 { break }
            peak = max(peak, ele(prev))
            lo = i - 1
            i -= 1
        }
        var hi = endIdx
        var trough = ele(allSamples[endIdx])
        var slowSince: Date?
        i = endIdx
        while i + 1 < allSamples.count {
            let next = allSamples[i + 1]
            if next.timestamp.timeIntervalSince(end) > 150 { break }
            if ele(next) > trough + 8 { break }
            if next.speedMetersPerSecond < 1.2 {
                if slowSince == nil { slowSince = next.timestamp }
                if let slowSince, next.timestamp.timeIntervalSince(slowSince) >= 20 { break }
            } else {
                slowSince = nil
            }
            trough = min(trough, ele(next))
            hi = i + 1
            i += 1
        }
        return Array(allSamples[lo...hi])
    }


    private func segmentVerticalGain(_ samples: [SkiTelemetrySample]) -> Double {
        guard let first = samples.first, let last = samples.last else { return 0 }
        if let b0 = first.relativeBaroMeters, let b1 = last.relativeBaroMeters {
            return max(0, b1 - b0)
        }
        return max(0, last.altitudeMeters - first.altitudeMeters)
    }

    private func segmentVerticalDrop(_ samples: [SkiTelemetrySample]) -> Double {
        guard let first = samples.first, let last = samples.last else { return 0 }
        if let b0 = first.relativeBaroMeters, let b1 = last.relativeBaroMeters {
            return max(0, b0 - b1)
        }
        return max(0, first.altitudeMeters - last.altitudeMeters)
    }
}
