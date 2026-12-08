import SwiftUI

/// Three short pages shown on first launch. Reopen any time from Help → Welcome to One Tool.
struct WelcomeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PrefKey.hasSeenWelcome) private var hasSeenWelcome = false
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true
    @State private var page = 0

    private let pageCount = 3
    private var isLastPage: Bool { page == pageCount - 1 }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch page {
                case 0: introPage
                case 1: howPage
                default: extrasPage
                }
            }
            .id(page)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, Theme.Space.xxl)
            .padding(.top, Theme.Space.xxl)

            Hairline()
            bottomBar
        }
        .frame(width: 580, height: 470)
        .background(Theme.canvas)
        .tint(Theme.control)
    }

    // MARK: Pages

    private var introPage: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            AppMark(size: 56)
            PageTitle(eyebrowSymbol: "hand.wave", eyebrow: "Welcome",
                      title: "One app for every file job",
                      subtitle: "Make files smaller, change their type, merge PDFs, zip and more. 30 tools, all in one place.")
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                PromiseRow(symbol: "lock.shield", title: "Private", text: "Everything runs on your Mac. Nothing is uploaded.")
                PromiseRow(symbol: "doc.on.doc", title: "Safe", text: "Your original files never change.")
                PromiseRow(symbol: "bolt", title: "Fast", text: "It uses your Mac's own built-in engines.")
            }
        }
    }

    private var howPage: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            PageTitle(eyebrowSymbol: "house", eyebrow: "How it works",
                      title: "Drop, then click",
                      subtitle: "Most jobs take one drop and one click.")
            VStack(alignment: .leading, spacing: 0) {
                StepRow(number: 1, symbol: "arrow.down.to.line", text: "Drop files on Home.")
                Hairline()
                StepRow(number: 2, symbol: "cursorarrow.click", text: "Click what you want, like Make smaller.")
                Hairline()
                StepRow(number: 3, symbol: "arrow.up.forward.app", text: "Drag the result into Mail, Messages or Finder.")
            }
            Label("Need more options? Click Fine-tune to open the full tool.", systemImage: "slider.horizontal.3")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryInk)
        }
    }

    private var extrasPage: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xl) {
            PageTitle(eyebrowSymbol: "sparkles", eyebrow: "Two handy extras",
                      title: "Find any tool fast",
                      subtitle: "Press ⌘K and type what you want, like “pdf small” or “heic”.")
            HStack(spacing: Theme.Space.s) {
                KeyCap(text: "⌘")
                KeyCap(text: "K")
                Text("opens search from anywhere")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondaryInk)
                    .padding(.leading, Theme.Space.xs)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Command K opens search from anywhere")

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionHeading(title: "Screenshots")
                Text("One Tool gives new screenshots clear names, so you can find them later. It does this from the menu bar.")
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundStyle(Theme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Toggle("Show One Tool in the menu bar", isOn: $showMenuBarIcon)
                    .toggleStyle(.switch)
                    .font(.system(size: 13))
                    .padding(.top, Theme.Space.xs)
            }
        }
    }

    // MARK: Bottom bar

    private var bottomBar: some View {
        HStack(spacing: Theme.Space.m) {
            PageDots(count: pageCount, current: page)
            Spacer()
            if !isLastPage {
                Button("Skip") { finish() }
                    .buttonStyle(TextLinkStyle())
                    .foregroundStyle(Theme.secondaryInk)
                    .keyboardShortcut(.cancelAction)
            }
            if page > 0 {
                Button("Back") { go(to: page - 1) }
                    .buttonStyle(QuietButtonStyle())
            }
            Button(isLastPage ? "Start" : "Next") {
                isLastPage ? finish() : go(to: page + 1)
            }
            .buttonStyle(PrimaryButtonStyle())
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, Theme.Space.m)
        .background(Theme.panel)
    }

    private func go(to newPage: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { page = newPage }
    }

    private func finish() {
        hasSeenWelcome = true
        dismiss()
    }
}

// MARK: - Pieces

private struct PromiseRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Image(systemName: symbol)
                .frame(width: 18)
                .foregroundStyle(Theme.highlight)
            Text("\(Text(title).fontWeight(.medium).foregroundStyle(Theme.ink))  \(Text(text).foregroundStyle(Theme.secondaryInk))")
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 13))
        .accessibilityElement(children: .combine)
    }
}

private struct StepRow: View {
    let number: Int
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Text("\(number)")
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.onAccent)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.accent))
            Image(systemName: symbol)
                .font(.system(size: 15))
                .frame(width: 22)
                .foregroundStyle(Theme.secondaryInk)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(Theme.ink)
            Spacer(minLength: 0)
        }
        .padding(.vertical, Theme.Space.m)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number): \(text)")
    }
}

private struct KeyCap: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.ink)
            .frame(minWidth: 34, minHeight: 34)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.hairline))
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Capsule()
                    .fill(index == current ? Theme.accent : Theme.hairline)
                    .frame(width: index == current ? 16 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}
