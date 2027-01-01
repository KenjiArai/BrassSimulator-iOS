import SwiftUI
import BrassCore

@MainActor
struct DemoView: View {
    @StateObject private var presenter: DemoPresenter
    @Environment(\.scenePhase) private var scenePhase

    init(presenter: @autoclosure @escaping () -> DemoPresenter) {
        _presenter = StateObject(wrappedValue: presenter())
    }

    var body: some View {
        let state = presenter.state
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("BrassSimulator").font(.system(size: 25, weight: .semibold, design: .rounded))
                    Text(state.scoreTitle).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text("Demo").font(.caption.weight(.semibold)).foregroundStyle(.cyan)
            }
            HStack {
                Text("Instrument").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Picker("Instrument", selection: Binding(
                    get: { state.selectedID },
                    set: { presenter.selectedInstrument($0) }
                )) {
                    ForEach(state.instruments) { item in Text(item.name).tag(item.id) }
                }
                .pickerStyle(.menu)
                .tint(.white)
                .disabled(state.instruments.isEmpty)
            }
            .padding(.horizontal, 12)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

            if let timeline = state.timeline, let instrument = state.instrument {
                let note = state.status == .playing || state.status == .paused ? timeline.activeNote(at: state.position) : nil
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading) {
                        Text(note.map { Pitch.name(of: $0.pitch.midi) } ?? "—")
                            .font(.system(size: 32, weight: .medium, design: .monospaced))
                        if let note {
                            Text("Written: \(Pitch.name(of: instrument.writtenPitch(for: note.pitch)))")
                                .font(.caption).foregroundStyle(.secondary)
                        } else {
                            Text("Sounding pitch").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Text("\(timeline.bpm(at: state.position), specifier: "%.0f") BPM")
                        .font(.system(.subheadline, design: .monospaced)).foregroundStyle(.secondary)
                }
                FingeringRollView(timeline: timeline, instrument: instrument, position: state.position, activeNote: note,
                                  isPlaying: state.status == .playing)
                HStack(spacing: 14) {
                    legend(.cyan, "Pressed")
                    legend(.white, "Open")
                    legend(.yellow, "Unverified / unresolved")
                    Spacer(minLength: 0)
                }.font(.caption2)
                ProgressView(value: min(state.position, timeline.duration), total: timeline.duration)
                    .tint(.cyan)
                HStack {
                    Text(timeLabel(state.position))
                    Spacer()
                    Text(timeLabel(timeline.duration))
                }.font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
            } else if state.isLoading {
                Spacer()
                ProgressView("Loading…")
                Spacer()
            } else {
                Spacer()
                Button("Retry", action: presenter.tappedRetry).buttonStyle(.bordered)
                Spacer()
            }

            if let error = state.error {
                Text(error).font(.caption).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 14) {
                Button(action: presenter.tappedStop) {
                    Image(systemName: "stop.fill").frame(width: 45, height: 46)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Stop")
                Button(action: state.status == .playing ? presenter.tappedPause : presenter.tappedPlay) {
                    Label(state.status == .playing ? LocalizedStringKey("Pause") : LocalizedStringKey("Play"),
                          systemImage: state.status == .playing ? "pause.fill" : "play.fill")
                        .font(.headline).frame(maxWidth: .infinity).frame(height: 46)
                }
                .buttonStyle(.borderedProminent).tint(.cyan).foregroundStyle(.black)
                .disabled(state.timeline == nil || state.isLoading)
            }
        }
        .padding(16)
        .background(Color(red: 0.055, green: 0.072, blue: 0.10).ignoresSafeArea())
        .onAppear { presenter.viewDidAppear() }
        .onDisappear { presenter.viewDidDisappear() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { presenter.interrupted() }
        }
    }

    private func legend(_ color: Color, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8)
            Text(title).foregroundStyle(.secondary)
        }
    }

    private func timeLabel(_ value: Double) -> String {
        let seconds = Int(max(0, value))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct FingeringRollView: View {
    let timeline: PerformanceTimeline
    let instrument: Instrument
    let position: TimeInterval
    let activeNote: PerformanceNote?
    let isPlaying: Bool

    private var laneIDs: [Int] {
        instrument.mechanism == .valve ? instrument.valves.map(\.id) : instrument.positions.map(\.id)
    }
    private var hasTrigger: Bool { instrument.tubes.contains { $0.triggerPressed } }

    var body: some View {
        Canvas { context, size in
            let meterX: CGFloat = 16
            let meterWidth: CGFloat = 24
            let left: CGFloat = 58
            let top: CGFloat = 28
            let line = max(top + 10, size.height - 46)
            let viewport = CGRect(x: left, y: top, width: max(0, size.width - left - 8), height: line - top + 5)
            let laneCount = max(1, laneIDs.count + (hasTrigger ? 1 : 0))
            let laneWidth = viewport.width / CGFloat(laneCount)
            let speed = (line - top) / 3 // next three seconds
            let panel = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 16)
            context.fill(panel, with: .color(.white.opacity(0.045)))
            let meterRect = CGRect(x: meterX, y: top, width: meterWidth, height: line - top)
            context.fill(Path(roundedRect: meterRect, cornerRadius: 9),
                         with: .linearGradient(Gradient(colors: [.gray, .blue, .green, .yellow, .white]),
                                               startPoint: CGPoint(x: meterX, y: line),
                                               endPoint: CGPoint(x: meterX, y: top)))
            if let note = activeNote {
                let pitches = timeline.notes.map { $0.pitch.midi }
                let low = Double((pitches.min() ?? 48) - 3)
                let high = Double((pitches.max() ?? 72) + 3)
                let value = (Double(note.pitch.midi) - low) / (high - low)
                let barY = line - CGFloat(value) * (line - top)
                let bar = Path(roundedRect: CGRect(x: meterX - 5, y: barY - 3, width: meterWidth + 10, height: 6), cornerRadius: 3)
                context.fill(bar, with: .color(.black.opacity(0.9)))
                context.stroke(bar, with: .color(.white.opacity(isPlaying ? 1 : 0.7)), lineWidth: 2)
            }
            context.draw(Text("EMB").font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary),
                         at: CGPoint(x: meterX + meterWidth / 2, y: 14))
            for index in 0..<laneCount {
                let x = left + CGFloat(index) * laneWidth
                let lane = CGRect(x: x + 2, y: top, width: max(0, laneWidth - 4), height: line - top)
                context.fill(Path(roundedRect: lane, cornerRadius: 5), with: .color(.white.opacity(index % 2 == 0 ? 0.05 : 0.025)))
                let title = index < laneIDs.count ? String(laneIDs[index]) : "T"
                context.draw(Text(title).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundColor(.secondary),
                             at: CGPoint(x: x + laneWidth / 2, y: 14))
            }
            var clip = context
            clip.clip(to: Path(viewport))
            for note in timeline.notes {
                guard note.endTime >= position, note.startTime <= position + 3 else { continue }
                let bottom = line - CGFloat(note.startTime - position) * speed
                let height = max(4, CGFloat(note.duration) * speed - 3)
                let y = bottom - height
                let result = note.fingeringResult
                if let fingering = result.fingering {
                    for (index, id) in laneIDs.enumerated() {
                        let open = fingering.isOpen && (instrument.mechanism == .valve || id == 1)
                        let pressed = instrument.mechanism == .valve ? fingering.valves.contains(id) : fingering.position == id
                        if open || pressed {
                            drawNote(in: clip, x: left + CGFloat(index) * laneWidth, y: y, width: laneWidth, height: height,
                                     color: open ? .white : .cyan, uncertain: result.isUnverified)
                        }
                    }
                    if hasTrigger && fingering.triggerPressed {
                        drawNote(in: clip, x: left + CGFloat(laneIDs.count) * laneWidth, y: y, width: laneWidth, height: height,
                                 color: .cyan, uncertain: result.isUnverified)
                    }
                } else {
                    let rect = CGRect(x: left + 3, y: y, width: max(0, viewport.width - 6), height: height)
                    clip.fill(Path(roundedRect: rect, cornerRadius: 5), with: .color(.yellow.opacity(0.25)))
                    clip.stroke(Path(roundedRect: rect, cornerRadius: 5), with: .color(.yellow), lineWidth: 1.5)
                    clip.draw(Text("!  " + Pitch.name(of: note.pitch.midi)).font(.caption.bold()).foregroundColor(.yellow),
                              at: CGPoint(x: rect.midX, y: rect.midY))
                }
            }
            var judgment = Path()
            judgment.move(to: CGPoint(x: left, y: line))
            judgment.addLine(to: CGPoint(x: size.width - 8, y: line))
            context.stroke(judgment, with: .color(.white.opacity(0.8)), lineWidth: 2)
            for index in 0..<laneCount {
                let id = index < laneIDs.count ? laneIDs[index] : 0
                let f = activeNote?.fingeringResult.fingering
                let active = index == laneIDs.count ? f?.triggerPressed == true :
                    (instrument.mechanism == .valve ? f?.valves.contains(id) == true : f?.position == id)
                let opened = index < laneIDs.count && f?.isOpen == true && (instrument.mechanism == .valve || id == 1)
                let x = left + CGFloat(index) * laneWidth
                let button = Path(roundedRect: CGRect(x: x + 3, y: line + 9, width: max(0, laneWidth - 6), height: 27), cornerRadius: 6)
                context.fill(button, with: .color(opened ? .white : active ? .cyan : .white.opacity(0.10)))
            }
        }
        .frame(minHeight: 200)
        .accessibilityLabel("Embouchure and fingering roll")
        .accessibilityValue(activeNote.map { Pitch.name(of: $0.pitch.midi) } ?? "—")
    }

    private func drawNote(in context: GraphicsContext, x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat,
                          color: Color, uncertain: Bool) {
        let rect = CGRect(x: x + 3, y: y, width: max(0, width - 6), height: height)
        let path = Path(roundedRect: rect, cornerRadius: 5)
        context.fill(path, with: .color(color.opacity(0.92)))
        if uncertain {
            context.stroke(path, with: .color(.yellow), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
        }
    }
}
