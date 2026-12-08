import AppKit
import AVFoundation
import OneToolKit
import SwiftUI

/// Pick part of a video by dragging, not by typing times.
/// A big preview of the frame under your handle, a filmstrip, and two green handles. Drag the middle to move the part.
struct MediaScrubber: View {
    let url: URL
    let duration: Double
    @Binding var start: Double
    @Binding var end: Double
    /// The longest part allowed (GIFs: 20 seconds).
    var maxLength: Double? = nil

    @State private var frames: [NSImage] = []
    @State private var hasVideo = true
    @State private var preview: NSImage?
    @State private var previewTime: Double = 0
    @State private var moveAnchor: (start: Double, end: Double, x: CGFloat)?

    private let stripHeight: CGFloat = 56
    private let handleWidth: CGFloat = 14
    private let minLength = 0.5

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            if hasVideo { previewFrame }
            strip
            times
        }
        .task(id: url) { await loadFrames() }
        .task(id: previewTime) { await loadPreview() }
    }

    // MARK: Preview

    private var previewFrame: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.well)
            if let preview {
                Image(nsImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Text(MediaTime.format(previewTime))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .glassSurface(in: Capsule())
                .padding(Theme.Space.s)
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
        .accessibilityElement()
        .accessibilityLabel("Frame at \(MediaTime.format(previewTime))")
    }

    // MARK: Strip

    private var strip: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)
            let startX = x(for: start, width: width)
            let endX = x(for: end, width: width)
            ZStack(alignment: .topLeading) {
                filmstrip(width: width)
                // Everything outside the part you keep is washed out.
                Rectangle().fill(Theme.canvas.opacity(0.72)).frame(width: startX)
                Rectangle().fill(Theme.canvas.opacity(0.72)).frame(width: max(width - endX, 0)).offset(x: endX)
                // The part you keep: drag it to move it.
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Theme.highlight, lineWidth: 3)
                    .contentShape(Rectangle())
                    .frame(width: max(endX - startX, 1), height: stripHeight)
                    .offset(x: startX)
                    .gesture(moveGesture(width: width))
                    .onHover { inside in
                        if inside { NSCursor.openHand.push() } else { NSCursor.pop() }
                    }
                handle(isStart: true, width: width).offset(x: startX - handleWidth / 2)
                handle(isStart: false, width: width).offset(x: endX - handleWidth / 2)
            }
            .coordinateSpace(name: "scrubber")
        }
        .frame(height: stripHeight)
        .padding(.horizontal, handleWidth / 2) // room for the handles at either end
    }

    @ViewBuilder
    private func filmstrip(width: CGFloat) -> some View {
        if frames.isEmpty {
            RoundedRectangle(cornerRadius: 6)
                .fill(Theme.well)
                .overlay {
                    Image(systemName: hasVideo ? "film" : "waveform")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(Theme.secondaryInk)
                }
                .frame(width: width, height: stripHeight)
        } else {
            HStack(spacing: 0) {
                ForEach(Array(frames.enumerated()), id: \.offset) { _, image in
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: width / CGFloat(frames.count), height: stripHeight)
                        .clipped()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private func handle(isStart: Bool, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Theme.highlight)
            .overlay(Capsule().fill(Theme.onControl).frame(width: 2, height: 18))
            .frame(width: handleWidth, height: stripHeight + 8)
            .offset(y: -4)
            .contentShape(Rectangle().inset(by: -6))
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("scrubber"))
                .onChanged { value in
                    let time = snap(time(for: value.location.x, width: width))
                    if isStart {
                        var lower: Double = 0
                        if let maxLength { lower = max(0, end - maxLength) }
                        start = min(max(time, lower), end - minLength)
                        previewTime = start
                    } else {
                        var upper = duration
                        if let maxLength { upper = min(duration, start + maxLength) }
                        end = max(min(time, upper), start + minLength)
                        previewTime = end
                    }
                })
            .onHover { inside in
                if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
            }
            .accessibilityElement()
            .accessibilityLabel(isStart ? "Start" : "End")
            .accessibilityValue(MediaTime.format(isStart ? start : end))
            .accessibilityAdjustableAction { direction in
                let step = direction == .increment ? 0.5 : -0.5
                if isStart { start = min(max(start + step, 0), end - minLength) } else {
                    end = max(min(end + step, duration), start + minLength)
                }
            }
    }

    private func moveGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("scrubber"))
            .onChanged { value in
                let anchor = moveAnchor ?? (start, end, value.startLocation.x)
                moveAnchor = anchor
                let length = anchor.end - anchor.start
                let shift = Double((value.location.x - anchor.x) / width) * duration
                let newStart = snap(min(max(anchor.start + shift, 0), duration - length))
                start = newStart
                end = newStart + length
                previewTime = start
            }
            .onEnded { _ in moveAnchor = nil }
    }

    // MARK: Times

    private var times: some View {
        HStack {
            Label("From \(MediaTime.format(start))", systemImage: "arrow.right.to.line")
            Spacer()
            Text("\(String(format: "%.1f", end - start)) seconds")
                .fontWeight(.medium)
                .foregroundStyle(Theme.ink)
            Spacer()
            Label("To \(MediaTime.format(end))", systemImage: "arrow.left.to.line")
        }
        .font(.system(size: 12))
        .monospacedDigit()
        .foregroundStyle(Theme.secondaryInk)
    }

    // MARK: Maths

    private func x(for time: Double, width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(time / duration, 0), 1)) * width
    }

    private func time(for x: CGFloat, width: CGFloat) -> Double {
        Double(min(max(x / width, 0), 1)) * duration
    }

    /// The engine works in tenths of a second.
    private func snap(_ time: Double) -> Double { (time * 10).rounded() / 10 }

    // MARK: Loading

    private func loadFrames() async {
        let asset = AVURLAsset(url: url)
        let videoTracks = (try? await asset.loadTracks(withMediaType: .video)) ?? []
        hasVideo = !videoTracks.isEmpty
        frames = []
        guard hasVideo, duration > 0 else { return }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 200, height: 200)
        let count = 12
        var images: [NSImage] = []
        for index in 0..<count {
            let seconds = duration * (Double(index) + 0.5) / Double(count)
            if let image = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image {
                images.append(NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height)))
            }
            if Task.isCancelled { return }
        }
        frames = images
        previewTime = start
        await loadPreview()
    }

    private func loadPreview() async {
        guard hasVideo else { return }
        try? await Task.sleep(for: .milliseconds(40)) // let a fast drag settle
        if Task.isCancelled { return }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 900, height: 900)
        let tolerance = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        let time = CMTime(seconds: min(previewTime, max(duration - 0.05, 0)), preferredTimescale: 600)
        if let image = try? await generator.image(at: time).image, !Task.isCancelled {
            preview = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        }
    }
}
