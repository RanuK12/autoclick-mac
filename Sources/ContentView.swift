import SwiftUI

struct ContentView: View {
    @ObservedObject var engine: AutoClickEngine

    private var isLocked: Bool {
        engine.isRunning || engine.isCountingDown
    }

    var body: some View {
        VStack(spacing: 14) {
            headerView

            if !engine.hasAccessibilityPermission {
                accessibilityBanner
            }

            // 1. Dónde hacer clic
            SectionCard(title: "Dónde hacer clic", icon: "scope") {
                Picker("", selection: $engine.positionMode) {
                    ForEach(PositionMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(isLocked)

                if engine.positionMode == .fixed {
                    HStack(spacing: 10) {
                        Button {
                            engine.pickPointOnScreen()
                        } label: {
                            Label("Elegir en pantalla", systemImage: "viewfinder")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.blue)
                        .controlSize(.regular)
                        .disabled(isLocked)
                    }

                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Text("X")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("X", value: $engine.targetX, format: .number.grouping(.never))
                                .textFieldStyle(.roundedBorder)
                                .monospacedDigit()
                                .disabled(isLocked)
                        }
                        HStack(spacing: 6) {
                            Text("Y")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            TextField("Y", value: $engine.targetY, format: .number.grouping(.never))
                                .textFieldStyle(.roundedBorder)
                                .monospacedDigit()
                                .disabled(isLocked)
                        }
                    }

                    Toggle("Mostrar mira en pantalla", isOn: $engine.showMarker)
                        .font(.subheadline)
                        .toggleStyle(.checkbox)
                } else {
                    Text("Hará clic donde esté el puntero en cada intervalo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            // 2. Cada cuánto hacer clic
            SectionCard(title: "Cada cuánto", icon: "timer") {
                HStack(spacing: 8) {
                    TextField("Intervalo", value: $engine.intervalValue, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder)
                        .monospacedDigit()
                        .frame(width: 90)
                        .disabled(isLocked)

                    Picker("", selection: $engine.intervalUnit) {
                        ForEach(IntervalUnit.allCases) { unit in
                            Text(unit.rawValue).tag(unit)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 80)
                    .disabled(isLocked)

                    Spacer()

                    // Quick interval presets
                    HStack(spacing: 4) {
                        PresetChip(label: "0.2s", active: isInterval(200, .milliseconds)) {
                            engine.intervalValue = 200; engine.intervalUnit = .milliseconds
                        }
                        PresetChip(label: "1s", active: isInterval(1, .seconds)) {
                            engine.intervalValue = 1; engine.intervalUnit = .seconds
                        }
                        PresetChip(label: "5s", active: isInterval(5, .seconds)) {
                            engine.intervalValue = 5; engine.intervalUnit = .seconds
                        }
                        PresetChip(label: "30s", active: isInterval(30, .seconds)) {
                            engine.intervalValue = 30; engine.intervalUnit = .seconds
                        }
                    }
                    .disabled(isLocked)
                }

                HStack(spacing: 8) {
                    Text("Tipo:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("", selection: $engine.clickType) {
                        ForEach(ClickType.allCases) { type in
                            Text(type.rawValue).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(isLocked)
                }
            }

            // 3. Por cuánto tiempo
            SectionCard(title: "Duración", icon: "hourglass") {
                Picker("", selection: $engine.limitMode) {
                    ForEach(LimitMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(isLocked)

                switch engine.limitMode {
                case .duration:
                    HStack(spacing: 8) {
                        TextField("Tiempo", value: $engine.durationValue, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .monospacedDigit()
                            .frame(width: 90)
                            .disabled(isLocked)

                        Picker("", selection: $engine.durationUnit) {
                            ForEach(DurationUnit.allCases) { unit in
                                Text(unit.rawValue).tag(unit)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 80)
                        .disabled(isLocked)

                        Spacer()

                        HStack(spacing: 4) {
                            PresetChip(label: "30s", active: isDuration(30, .seconds)) {
                                engine.durationValue = 30; engine.durationUnit = .seconds
                            }
                            PresetChip(label: "2m", active: isDuration(2, .minutes)) {
                                engine.durationValue = 2; engine.durationUnit = .minutes
                            }
                            PresetChip(label: "10m", active: isDuration(10, .minutes)) {
                                engine.durationValue = 10; engine.durationUnit = .minutes
                            }
                            PresetChip(label: "1h", active: isDuration(1, .hours)) {
                                engine.durationValue = 1; engine.durationUnit = .hours
                            }
                        }
                        .disabled(isLocked)
                    }

                case .count:
                    HStack(spacing: 8) {
                        TextField("Cantidad", value: $engine.maxClicks, format: .number.grouping(.never))
                            .textFieldStyle(.roundedBorder)
                            .monospacedDigit()
                            .frame(width: 90)
                            .disabled(isLocked)
                        Text("clics")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Spacer()

                        HStack(spacing: 4) {
                            PresetChip(label: "10", active: engine.maxClicks == 10) { engine.maxClicks = 10 }
                            PresetChip(label: "50", active: engine.maxClicks == 50) { engine.maxClicks = 50 }
                            PresetChip(label: "100", active: engine.maxClicks == 100) { engine.maxClicks = 100 }
                            PresetChip(label: "500", active: engine.maxClicks == 500) { engine.maxClicks = 500 }
                        }
                        .disabled(isLocked)
                    }

                case .unlimited:
                    Text("Seguirá activo hasta que presiones Detener, ESC o ⌘⇧S.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    Text("Espera antes de empezar:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: $engine.startDelay) {
                        Text("0s").tag(0)
                        Text("3s").tag(3)
                        Text("5s").tag(5)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 130)
                    .disabled(isLocked)
                }
            }

            // 4. Status + Main Action
            VStack(spacing: 10) {
                if engine.isRunning || engine.clicksPerformed > 0 {
                    VStack(spacing: 6) {
                        HStack {
                            Label("\(engine.clicksPerformed) clics", systemImage: "cursorarrow.click.2")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                            Spacer()
                            if let remaining = engine.remainingText {
                                Text(remaining)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                        }

                        if let progress = engine.progress {
                            ProgressView(value: progress)
                                .tint(.green)
                        }
                    }
                    .padding(.horizontal, 4)
                }

                Button {
                    engine.toggleStartStop()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isLocked ? "stop.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                        Text(actionButtonTitle)
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(isLocked ? "ESC / ⌘⇧S" : "⌘⇧S")
                            .font(.caption.monospaced())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 5))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isLocked ? Color.red : Color.accentColor)
                )
                .shadow(color: (isLocked ? Color.red : Color.accentColor).opacity(0.28), radius: 6, y: 2)

                Text(engine.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(16)
        .frame(width: 400)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Subviews

    private var headerView: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.blue, Color.indigo],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 34, height: 34)
                Image(systemName: "cursorarrow.click.badge.clock")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("AutoClick")
                    .font(.headline)
                Text("Programador de clics")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Status pill
            HStack(spacing: 5) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(statusBadge)
                    .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(statusColor.opacity(0.14), in: Capsule())

            Button {
                engine.alwaysOnTop.toggle()
            } label: {
                Image(systemName: engine.alwaysOnTop ? "pin.fill" : "pin.slash")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(engine.alwaysOnTop ? Color.accentColor : Color.secondary)
                    .frame(width: 26, height: 26)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
            .help(engine.alwaysOnTop ? "Ventana siempre visible (activado)" : "Ventana siempre visible (desactivado)")
        }
    }

    private var accessibilityBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.shield.fill")
                .font(.title3)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text("Permiso de Accesibilidad requerido")
                    .font(.caption.weight(.semibold))
                Text("Habilitá AutoClick en Privacidad → Accesibilidad para poder hacer clics.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Dar permiso") {
                engine.requestAccessibilityPermission()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .controlSize(.small)
        }
        .padding(10)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private var actionButtonTitle: String {
        if engine.isCountingDown {
            return "Cancelar (\(engine.countdownRemaining)s)"
        } else if engine.isRunning {
            return "Detener autoclic"
        } else {
            return "Iniciar autoclic"
        }
    }

    private var statusBadge: String {
        if engine.isRunning { return "Activo" }
        if engine.isCountingDown { return "En \(engine.countdownRemaining)s" }
        return "Listo"
    }

    private var statusColor: Color {
        if engine.isRunning { return .green }
        if engine.isCountingDown { return .orange }
        return .secondary
    }

    private func isInterval(_ val: Double, _ unit: IntervalUnit) -> Bool {
        engine.intervalValue == val && engine.intervalUnit == unit
    }

    private func isDuration(_ val: Double, _ unit: DurationUnit) -> Bool {
        engine.durationValue == val && engine.durationUnit == unit
    }
}

// MARK: - Reusable Components

private struct SectionCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct PresetChip: View {
    let label: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(active ? Color.accentColor.opacity(0.6) : Color.clear, lineWidth: 1)
                )
                .foregroundStyle(active ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }
}
