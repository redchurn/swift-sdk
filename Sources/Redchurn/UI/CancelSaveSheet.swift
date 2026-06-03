import SwiftUI

@available(iOS 15.0, *)
public struct CancelSaveSheet: View {
    @ObservedObject private var controller: RedchurnCancelFlowController
    public var onDeclineCompleted: (() -> Void)?

    public init(
        controller: RedchurnCancelFlowController,
        onDeclineCompleted: (() -> Void)? = nil
    ) {
        self.controller = controller
        self.onDeclineCompleted = onDeclineCompleted
    }

    public var body: some View {
        EmptyView()
            .sheet(isPresented: Binding(
                get: { controller.isVisible },
                set: { newValue in if !newValue { controller.dismiss() } }
            )) {
                if let session = controller.session {
                    SheetContent(
                        session: session,
                        style: controller.style,
                        busy: controller.busy,
                        controller: controller,
                        onAccepted: { offer in
                            Task {
                                await controller.handleOutcome(.accepted(offer: offer, metadata: nil))
                            }
                        },
                        onDecline: {
                            Task {
                                await controller.handleOutcome(.declined(metadata: nil))
                                onDeclineCompleted?()
                            }
                        }
                    )
                    .presentationDetents([.medium, .large])
                }
            }
    }
}

@available(iOS 15.0, *)
private struct SheetContent: View {
    let session: RedchurnCancelSession
    let style: RedchurnInAppStyle
    let busy: Bool
    let controller: RedchurnCancelFlowController
    let onAccepted: (RedchurnResolvedCancelOffer) -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            handle.padding(.top, 8).frame(maxWidth: .infinity)

            Text(session.title)
                .font(.system(size: style.titleFontSize + 4, weight: fontWeight(style.titleFontWeight)))
                .foregroundColor(RedchurnColor.color(style.textColor))
                .padding(.horizontal, 20).padding(.top, 4)
                .accessibilityAddTraits(.isHeader)

            if !session.message.isEmpty {
                Text(session.message)
                    .font(.system(size: style.bodyFontSize + 2, weight: fontWeight(style.bodyFontWeight)))
                    .foregroundColor(RedchurnColor.color(style.secondaryTextColor))
                    .padding(.horizontal, 20).padding(.top, 8)
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    if session.step == .survey {
                        ForEach(session.surveyReasons ?? []) { reason in
                            Button {
                                controller.selectSurveyReason(reason.reasonKey)
                            } label: {
                                Text(reason.label)
                                    .font(.system(size: style.bodyFontSize + 3, weight: fontWeight(style.buttonFontWeight)))
                                    .foregroundColor(RedchurnColor.color(style.textColor))
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .padding(14)
                                    .background(optionBackground)
                            }
                            .buttonStyle(.plain)
                            .disabled(busy)
                            .accessibilityLabel(reason.label)
                        }
                    } else {
                        ForEach(session.offers) { offer in
                            OfferCard(
                                offer: offer,
                                style: style,
                                busy: busy,
                                onAccepted: { pauseMonths in
                                    guard let resolved = controller.resolveOffer(
                                        offerKey: offer.offerKey,
                                        pauseMonths: pauseMonths
                                    ) else { return }
                                    onAccepted(resolved)
                                }
                            )
                        }
                    }
                }
                .padding(20)
            }

            Button(action: onDecline) {
                HStack {
                    if busy {
                        ProgressView().tint(RedchurnColor.color(style.secondaryTextColor))
                    } else {
                        Text(session.declineLabel)
                            .font(.system(size: style.bodyFontSize + 2, weight: fontWeight(style.bodyFontWeight)))
                            .foregroundColor(RedchurnColor.color(style.secondaryTextColor))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .disabled(busy)
            .padding(.bottom, 16)
            .accessibilityLabel(session.declineLabel)
        }
        .background(RedchurnColor.color(style.sheetBackgroundColor))
    }

    private var optionBackground: some View {
        RoundedRectangle(cornerRadius: style.borderRadius)
            .stroke(RedchurnColor.color(style.textColor).opacity(0.15), lineWidth: 1)
            .background(
                RoundedRectangle(cornerRadius: style.borderRadius)
                    .fill(RedchurnColor.color(style.textColor).opacity(0.04))
            )
    }

    private func fontWeight(_ value: Int) -> Font.Weight {
        switch value {
        case 800: return .heavy
        case 700: return .bold
        case 600: return .semibold
        case 500: return .medium
        default: return .regular
        }
    }

    private var handle: some View {
        Capsule()
            .fill(Color.gray.opacity(0.3))
            .frame(width: 36, height: 4)
    }
}

@available(iOS 15.0, *)
private struct OfferCard: View {
    let offer: RedchurnCancelOffer
    let style: RedchurnInAppStyle
    let busy: Bool
    let onAccepted: (Int?) -> Void

    @State private var selectedPauseMonth: Int?

    private var pauseMonths: [Int] {
        guard offer.offerKey == .pause else { return [] }
        guard case .array(let values) = offer.config["months"] else { return [] }
        return values.compactMap { value in
            if case .int(let month) = value { return month }
            if case .double(let month) = value { return Int(month) }
            return nil
        }
    }

    private var discountPercent: Int? {
        guard offer.offerKey == .discount else { return nil }
        if case .int(let percent) = offer.config["percent"] { return percent }
        if case .double(let percent) = offer.config["percent"] { return Int(percent) }
        return nil
    }

    private var discountMonths: Int? {
        guard offer.offerKey == .discount else { return nil }
        if case .int(let months) = offer.config["months"] { return months }
        if case .double(let months) = offer.config["months"] { return Int(months) }
        return nil
    }

    private var needsPausePicker: Bool {
        offer.offerKey == .pause && pauseMonths.count > 1
    }

    private var canAccept: Bool {
        if !needsPausePicker { return true }
        return selectedPauseMonth != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(offer.label)
                    .font(.system(size: style.bodyFontSize + 3, weight: fontWeight(style.buttonFontWeight)))
                    .foregroundColor(RedchurnColor.color(style.textColor))
                Spacer()
                if let percent = discountPercent {
                    Text("-\(percent)%")
                        .font(.system(size: style.bodyFontSize, weight: .bold))
                        .foregroundColor(RedchurnColor.color(style.accentColor))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(RedchurnColor.color(style.accentColor).opacity(0.12))
                        )
                }
            }

            if !offer.helper.isEmpty {
                Text(offer.helper)
                    .font(.system(size: style.bodyFontSize))
                    .foregroundColor(RedchurnColor.color(style.secondaryTextColor))
            }

            if let percent = discountPercent, let months = discountMonths, months > 0 {
                Text("\(months) month\(months == 1 ? "" : "s") at \(percent)% off")
                    .font(.system(size: style.bodyFontSize - 1))
                    .foregroundColor(RedchurnColor.color(style.secondaryTextColor))
            }

            if needsPausePicker {
                Text("Choose pause duration")
                    .font(.system(size: style.bodyFontSize - 1))
                    .foregroundColor(RedchurnColor.color(style.secondaryTextColor))

                HStack(spacing: 8) {
                    ForEach(pauseMonths, id: \.self) { month in
                        Button {
                            selectedPauseMonth = month
                        } label: {
                            Text("\(month) mo")
                                .font(.system(size: style.bodyFontSize, weight: selectedPauseMonth == month ? .semibold : .medium))
                                .foregroundColor(
                                    selectedPauseMonth == month
                                        ? RedchurnColor.color(style.accentColor)
                                        : RedchurnColor.color(style.textColor)
                                )
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: style.borderRadius)
                                        .stroke(
                                            selectedPauseMonth == month
                                                ? RedchurnColor.color(style.accentColor)
                                                : RedchurnColor.color(style.textColor).opacity(0.15),
                                            lineWidth: 1
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(busy)
                    }
                }
            }

            Button {
                let pauseMonth = selectedPauseMonth ?? (pauseMonths.count == 1 ? pauseMonths.first : nil)
                onAccepted(pauseMonth)
            } label: {
                Text(acceptLabel)
                    .font(.system(size: style.bodyFontSize + 1, weight: fontWeight(style.buttonFontWeight)))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        RoundedRectangle(cornerRadius: style.borderRadius)
                            .fill(RedchurnColor.color(style.accentColor).opacity(canAccept ? 1 : 0.5))
                    )
            }
            .buttonStyle(.plain)
            .disabled(busy || !canAccept)
        }
        .padding(14)
        .background(optionBackground)
    }

    private var acceptLabel: String {
        if needsPausePicker {
            if let month = selectedPauseMonth {
                return "Pause for \(month) month\(month == 1 ? "" : "s")"
            }
            return "Select a duration"
        }
        return offer.label
    }

    private var optionBackground: some View {
        RoundedRectangle(cornerRadius: style.borderRadius)
            .stroke(RedchurnColor.color(style.textColor).opacity(0.15), lineWidth: 1)
            .background(
                RoundedRectangle(cornerRadius: style.borderRadius)
                    .fill(RedchurnColor.color(style.textColor).opacity(0.04))
            )
    }

    private func fontWeight(_ value: Int) -> Font.Weight {
        switch value {
        case 800: return .heavy
        case 700: return .bold
        case 600: return .semibold
        case 500: return .medium
        default: return .regular
        }
    }
}
