import SwiftUI
import UIKit

final class TextInputBox: ObservableObject {
    weak var textView: UITextView?
    func currentKeyboardLanguage() -> String? {
        textView?.textInputMode?.primaryLanguage
    }
}

struct ComposerTextView: UIViewRepresentable {
    var maxHeight: CGFloat = 460
    @Binding var text: String
    @Binding var measuredHeight: CGFloat
    let inputBox: TextInputBox
    let textColor: UIColor
    let tintColor: UIColor
    let barBackgroundColor: UIColor
    var onFocusChange: (Bool) -> Void = { _ in }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.isScrollEnabled = true
        tv.textContainerInset = UIEdgeInsets(top: 9, left: 0, bottom: 9, right: 0)
        tv.textContainer.lineFragmentPadding = 0
        tv.adjustsFontForContentSizeCategory = true
        tv.font = ToaFont.plexUIFont(16, .regular, relativeTo: .body, maximumPointSize: 28)
        tv.textAlignment = .natural
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let accessory = KeyboardAccessoryView(
            backgroundColor: barBackgroundColor,
            tintColor: tintColor,
            target: context.coordinator,
            action: #selector(Coordinator.doneTapped)
        )
        tv.inputAccessoryView = accessory
        inputBox.textView = tv
        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        context.coordinator.parent = self
        inputBox.textView = uiView
        let changed = uiView.text != text
        if changed { uiView.text = text }
        uiView.textColor = textColor
        uiView.tintColor = tintColor
        if let accessory = uiView.inputAccessoryView as? KeyboardAccessoryView {
            accessory.applyColors(background: barBackgroundColor, tint: tintColor)
        }
        uiView.font = ToaFont.plexUIFont(16, .regular, relativeTo: .body, maximumPointSize: 28)
        let width = uiView.bounds.width > 10 ? uiView.bounds.width : 240
        let needed = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let clamped = min(max(needed, 40), maxHeight)
        uiView.isScrollEnabled = needed > maxHeight
        if abs(measuredHeight - clamped) > 0.5 {
            DispatchQueue.main.async { measuredHeight = clamped }
        }
        if changed || uiView.isScrollEnabled {
            DispatchQueue.main.async {
                let end = max(0, (uiView.text as NSString).length)
                uiView.scrollRangeToVisible(NSRange(location: end, length: 0))
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 200
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: min(max(size.height, 40), maxHeight))
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ComposerTextView
        init(_ parent: ComposerTextView) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) {
            if parent.text != textView.text { parent.text = textView.text }
        }
        @objc func doneTapped() { hideKeyboard() }
        func textViewDidBeginEditing(_ textView: UITextView) { parent.onFocusChange(true) }
        func textViewDidEndEditing(_ textView: UITextView) { parent.onFocusChange(false) }
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}


final class KeyboardAccessoryView: UIView {
    private let doneButton = UIButton(type: .system)

    init(backgroundColor: UIColor, tintColor: UIColor, target: Any?, action: Selector) {
        super.init(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 44))
        self.backgroundColor = backgroundColor
        doneButton.setTitle("تم", for: .normal)
        doneButton.titleLabel?.font = UIFont(name: "Cairo-Regular_SemiBold", size: 15) ?? UIFont(name: "Cairo-Regular", size: 15) ?? .systemFont(ofSize: 15, weight: .semibold)
        doneButton.setTitleColor(tintColor, for: .normal)
        doneButton.addTarget(target, action: action, for: .touchUpInside)
        doneButton.translatesAutoresizingMaskIntoConstraints = false
        addSubview(doneButton)
        NSLayoutConstraint.activate([
            doneButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            doneButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            doneButton.heightAnchor.constraint(equalToConstant: 34)
        ])
        autoresizingMask = [.flexibleWidth]
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func applyColors(background: UIColor, tint: UIColor) {
        backgroundColor = background
        doneButton.setTitleColor(tint, for: .normal)
    }
}
