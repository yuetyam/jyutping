import SwiftUI
import CommonExtensions

struct CandidateStackView: View {

        @EnvironmentObject private var context: InputContext
        @Environment(\.colorScheme) private var colorScheme

        private let preferredAccentColor: PreferredAccentColor = AppSettings.preferredAccentColor
        private let pageOrientation: CandidatePageOrientation = AppSettings.candidatePageOrientation
        private let commentScene: CommentDisplayScene = AppSettings.commentDisplayScene
        private let savedCommentStyle: CommentDisplayStyle = AppSettings.commentDisplayStyle
        private let toneStyle: ToneDisplayStyle = AppSettings.toneDisplayStyle
        private let toneColor: ToneDisplayColor = AppSettings.toneDisplayColor
        private let labelSet: LabelSet = AppSettings.labelSet
        private let isLabelLastZero: Bool = AppSettings.isLabelLastZero
        private let isCompatibleModeOn: Bool = AppSettings.isCompatibleModeOn
        private let lineSpacing: CGFloat = CGFloat(AppSettings.candidateLineSpacing)
        private let innerCornerRadius: CGFloat = CGFloat(AppSettings.innerCornerRadius)

        var body: some View {
                let commentStyle: CommentDisplayStyle = switch commentScene {
                case .all: savedCommentStyle
                case .reverseLookup: context.isReverseLookup ? savedCommentStyle : .noComments
                case .noneOfAll: .noComments
                }
                let highlightedIndex: Int = context.highlightedIndex
                let highlightedBackColor: Color = switch preferredAccentColor {
                case .auto, .default: Color.accentColor
                case .monochrome: Color.textBackgroundColor
                case .reversedMonochrome : Color.textColor
                default: preferredAccentColor.color(of: colorScheme)
                }
                let highlightedTextColor: Color = switch preferredAccentColor {
                case .monochrome: Color.textColor
                case .reversedMonochrome: Color.textBackgroundColor
                default: Color.white
                }
                let labelColors: LabelColors = LabelColors(backColor: Color.clear, foreColor: Color.primary, activeBackColor: highlightedBackColor, activeForeColor: highlightedTextColor)
                switch pageOrientation {
                case .horizontal:
                        HStack(alignment: commentStyle.horizontalPageAlignment, spacing: 0) {
                                ForEach(context.displayCandidates.indices, id: \.self) { index in
                                        ZStack {
                                                RoundedRectangle(cornerRadius: innerCornerRadius)
                                                        .fill((index == highlightedIndex) ? labelColors.activeBackColor : labelColors.backColor)
                                                HorizontalPageCandidateLabel(
                                                        isHighlighted: index == highlightedIndex,
                                                        index: index,
                                                        candidate: context.displayCandidates[index],
                                                        commentStyle: commentStyle,
                                                        toneStyle: toneStyle,
                                                        toneColor: toneColor,
                                                        labelSet: labelSet,
                                                        isLabelLastZero: isLabelLastZero,
                                                        compatibleMode: isCompatibleModeOn
                                                )
                                                .foregroundStyle((index == highlightedIndex) ? labelColors.activeForeColor : labelColors.foreColor)
                                                .padding(.vertical, 2)
                                                .padding(.trailing, 3)
                                                .padding(.horizontal, lineSpacing / 2.0)
                                                .fixedSize()
                                        }
                                        .contentShape(.rect)
                                        .onHover { isHovering in
                                                guard isHovering else { return }
                                                guard index != highlightedIndex else { return }
                                                guard NSEvent.mouseLocation != context.mouseLocation else { return }
                                                NotificationCenter.default.post(name: .highlightIndex, object: nil, userInfo: [NotificationKey.highlightIndex : index])
                                        }
                                        .onTapGesture {
                                                NotificationCenter.default.post(name: .selectIndex, object: nil, userInfo: [NotificationKey.selectIndex : index])
                                        }
                                }
                        }
                case .vertical:
                        VStack(alignment: .leading, spacing: 0) {
                                ForEach(context.displayCandidates.indices, id: \.self) { index in
                                        ZStack(alignment: .leading) {
                                                RoundedRectangle(cornerRadius: innerCornerRadius)
                                                        .fill((index == highlightedIndex) ? labelColors.activeBackColor : labelColors.backColor)
                                                VerticalPageCandidateLabel(
                                                        isHighlighted: index == highlightedIndex,
                                                        index: index,
                                                        candidate: context.displayCandidates[index],
                                                        commentStyle: commentStyle,
                                                        toneStyle: toneStyle,
                                                        toneColor: toneColor,
                                                        labelSet: labelSet,
                                                        isLabelLastZero: isLabelLastZero,
                                                        compatibleMode: isCompatibleModeOn
                                                )
                                                .foregroundStyle((index == highlightedIndex) ? labelColors.activeForeColor : labelColors.foreColor)
                                                .padding(.horizontal, 3)
                                                .padding(.vertical, lineSpacing / 2.0)
                                                .fixedSize()
                                        }
                                        .contentShape(.rect)
                                        .onHover { isHovering in
                                                guard isHovering else { return }
                                                guard index != highlightedIndex else { return }
                                                guard NSEvent.mouseLocation != context.mouseLocation else { return }
                                                NotificationCenter.default.post(name: .highlightIndex, object: nil, userInfo: [NotificationKey.highlightIndex : index])
                                        }
                                        .onTapGesture {
                                                NotificationCenter.default.post(name: .selectIndex, object: nil, userInfo: [NotificationKey.selectIndex : index])
                                        }
                                }
                        }
                }
        }
}

private extension CommentDisplayStyle {
        var horizontalPageAlignment: VerticalAlignment {
                switch self {
                case .top: .lastTextBaseline
                case .bottom: .firstTextBaseline
                case .right: .center
                case .noComments: .center
                }
        }
}
