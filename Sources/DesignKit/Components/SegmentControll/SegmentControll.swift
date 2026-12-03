//
//  File.swift
//  DesignKit
//
//  Created by mohsen Hashemloo on 1405/8/22.
//

import Foundation
import UIKit

// MARK: - SegmentItem

/// Adopt this on a segment view to control how it looks when it becomes
/// selected or deselected.
///
/// Segment views that don't conform are dimmed with `alpha` instead, which is
/// enough for simple content.
protocol SegmentItem: AnyObject {
    /// Called for every selection change, including the initial one.
    func setSelected(_ isSelected: Bool, animated: Bool)
}

// MARK: - SegmentedControl

/// A `UISegmentedControl` look-alike that renders arbitrary `UIView`s as segments.
///
/// ```swift
/// let control = SegmentedControl(items: [
///     IconTitleSegmentView(symbolName: "sun.max", title: "Day"),
///     IconTitleSegmentView(symbolName: "calendar", title: "Week"),
/// ])
/// control.addTarget(self, action: #selector(selectionChanged), for: .valueChanged)
/// ```
///
/// Behaviour
/// ---------
/// - Reports selection through `.valueChanged`, like `UISegmentedControl`.
/// - Supports press-and-drag selection: touches are tracked by the control, so
///   the user can slide between segments before releasing.
/// - Segment views are *presentational*. Because the control handles touches
///   itself, `isUserInteractionEnabled` is switched off on every segment view.
///   Put interactive controls outside the segments.
/// - Programmatic changes do not fire `.valueChanged` (same as UIKit).
final class SegmentedControl: UIControl {

    // MARK: - Configuration

    /// Height reported by `intrinsicContentSize`. Defaults to 32pt, matching
    /// `UISegmentedControl`.
    var preferredHeight: CGFloat = 32 {
        didSet {
            guard preferredHeight != oldValue else { return }
            invalidateIntrinsicContentSize()
        }
    }

    /// The rounded background behind all segments.
    var trackColor: UIColor = .tertiarySystemFill {
        didSet { backgroundColor = trackColor }
    }

    /// The sliding pill drawn behind the selected segment.
    var indicatorColor: UIColor = .systemBackground {
        didSet { indicatorView.backgroundColor = indicatorColor }
    }

    /// Inset of the pill inside its segment slot.
    var indicatorInsets = UIEdgeInsets(top: 2, left: 2, bottom: 2, right: 2) {
        didSet { setNeedsLayout() }
    }

    /// Inset of the segment views inside the track.
    var contentInsets = UIEdgeInsets.zero {
        didSet { updateStackConstraints() }
    }

    /// Corner radius of the track. The pill uses half its own height, so it
    /// always stays a capsule.
    var cornerRadius: CGFloat = 9 {
        didSet { layer.cornerRadius = cornerRadius }
    }

    /// Corner radius of the pill. `nil` (the default) keeps it a full capsule.
    var indicatorCornerRadius: CGFloat? {
        didSet { setNeedsLayout() }
    }

    /// Duration of the pill animation. Set to `0` to disable it.
    var selectionAnimationDuration: TimeInterval = 0.25

    /// Dims segment views that don't conform to `SegmentItem` when unselected.
    var dimsUnselectedItems = true

    /// Draws a small shadow under the pill. The shadow is clipped by the
    /// control's rounded bounds.
    var showsIndicatorShadow = false {
        didSet { updateIndicatorShadow() }
    }

    // MARK: - Items

    private(set) var items: [UIView] = []

    /// Replaces every segment. The selection is clamped to the new count.
    func setItems(_ newItems: [UIView], animated: Bool = false) {
        stackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        items = newItems
        for item in newItems {
            // The control tracks touches itself; see the type-level docs.
            item.isUserInteractionEnabled = false
            stackView.addArrangedSubview(item)
        }

        currentIndex = newItems.isEmpty ? 0 : min(currentIndex, newItems.count - 1)
        applySelection(animated: animated)
        updateAccessibilityValue()
    }

    // MARK: - Selection

    private var currentIndex = 0

    /// The selected segment. Setting this does not send `.valueChanged`.
    var selectedIndex: Int {
        get { currentIndex }
        set { setSelectedIndex(newValue, animated: false, sendAction: false) }
    }

    /// The selected segment's view, if any.
    var selectedItem: UIView? {
        items.indices.contains(currentIndex) ? items[currentIndex] : nil
    }

    /// Selects a segment, clamping out-of-range values.
    ///
    /// - Parameters:
    ///   - index: Target segment.
    ///   - animated: Animates the pill when the selection actually changes.
    ///   - sendAction: Fires `.valueChanged` (and a haptic tap) on change.
    ///     Defaults to `false` so programmatic updates stay silent.
    func setSelectedIndex(_ index: Int, animated: Bool, sendAction: Bool = false) {
        guard !items.isEmpty else { return }

        let clamped = min(max(index, 0), items.count - 1)
        let didChange = clamped != currentIndex
        currentIndex = clamped

        applySelection(animated: animated && didChange)

        guard didChange else { return }
        updateAccessibilityValue()

        if sendAction {
            UISelectionFeedbackGenerator().selectionChanged()
            sendActions(for: .valueChanged)
        }
    }

    // MARK: - Views

    private let stackView = UIStackView()
    private let indicatorView = UIView()
    private var stackConstraints: [NSLayoutConstraint] = []
    private var indexAtTrackingStart = 0

    // MARK: - Init

    init(items: [UIView]) {
        super.init(frame: .zero)
        setUp()
        setItems(items)
    }

    required init?(coder: NSCoder) {
        fatalError("Use init(items:) — segments cannot be configured from a nib.")
    }

    private func setUp() {
        backgroundColor = trackColor
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        clipsToBounds = true

        indicatorView.isUserInteractionEnabled = false
        indicatorView.backgroundColor = indicatorColor
        indicatorView.layer.cornerCurve = .continuous
        addSubview(indicatorView)   // sits behind the segments

        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        stackView.alignment = .fill
        stackView.spacing = 0
        stackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stackView)

        updateStackConstraints()
        updateIndicatorShadow()

        isAccessibilityElement = true
        accessibilityTraits = .adjustable
    }

    // MARK: - Layout

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: preferredHeight)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateIndicatorFrame(animated: false)
    }

    private func updateStackConstraints() {
        NSLayoutConstraint.deactivate(stackConstraints)
        stackConstraints = [
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: contentInsets.left),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -contentInsets.right),
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: contentInsets.top),
            stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -contentInsets.bottom),
        ]
        NSLayoutConstraint.activate(stackConstraints)
        setNeedsLayout()
    }

    private func indicatorFrame(for index: Int) -> CGRect {
        let track = bounds.inset(by: contentInsets)
        let slotWidth = track.width / CGFloat(max(items.count, 1))
        let slot = CGRect(
            x: track.minX + slotWidth * CGFloat(index),
            y: track.minY,
            width: slotWidth,
            height: track.height
        )
        return slot.inset(by: indicatorInsets)
    }

    private func updateIndicatorFrame(animated: Bool) {
        guard !items.isEmpty, bounds.width > 0, bounds.height > 0 else { return }

        let target = indicatorFrame(for: currentIndex)
        indicatorView.layer.cornerRadius = indicatorCornerRadius ?? max(0, target.height / 2)

        guard animated, selectionAnimationDuration > 0 else {
            indicatorView.frame = target
            return
        }

        UIView.animate(
            withDuration: selectionAnimationDuration,
            delay: 0,
            usingSpringWithDamping: 0.9,
            initialSpringVelocity: 0,
            options: [.beginFromCurrentState, .allowUserInteraction]
        ) {
            self.indicatorView.frame = target
        }
    }

    private func updateIndicatorShadow() {
        indicatorView.layer.shadowColor = UIColor.black.cgColor
        indicatorView.layer.shadowOpacity = showsIndicatorShadow ? 0.12 : 0
        indicatorView.layer.shadowRadius = 3
        indicatorView.layer.shadowOffset = CGSize(width: 0, height: 1)
    }

    // MARK: - Selection rendering

    private func applySelection(animated: Bool) {
        updateIndicatorFrame(animated: animated)

        for (index, item) in items.enumerated() {
            let isSelected = index == currentIndex

            if let styledItem = item as? SegmentItem {
                styledItem.setSelected(isSelected, animated: animated)
            } else if dimsUnselectedItems {
                let targetAlpha: CGFloat = isSelected ? 1 : 0.55
                guard animated, selectionAnimationDuration > 0 else {
                    item.alpha = targetAlpha
                    continue
                }
                UIView.animate(
                    withDuration: selectionAnimationDuration,
                    delay: 0,
                    options: [.beginFromCurrentState, .allowUserInteraction]
                ) {
                    item.alpha = targetAlpha
                }
            }
        }
    }

    // MARK: - Touch tracking

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard isEnabled, let index = index(at: touch.location(in: self)) else { return false }
        indexAtTrackingStart = currentIndex
        setSelectedIndex(index, animated: true, sendAction: true)
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard isEnabled, let index = index(at: touch.location(in: self)) else { return true }
        setSelectedIndex(index, animated: true, sendAction: true)
        return true
    }

    override func cancelTracking(with event: UIEvent?) {
        setSelectedIndex(indexAtTrackingStart, animated: true)
    }

    private func index(at point: CGPoint) -> Int? {
        guard !items.isEmpty else { return nil }

        let track = bounds.inset(by: contentInsets)
        let slotWidth = track.width / CGFloat(items.count)
        guard slotWidth > 0 else { return nil }

        let raw = Int(((point.x - track.minX) / slotWidth).rounded(.down))
        return min(max(raw, 0), items.count - 1)
    }

    // MARK: - Enabled state

    override var isEnabled: Bool {
        didSet {
            alpha = isEnabled ? 1 : 0.4
            accessibilityTraits = isEnabled ? .adjustable : [.adjustable, .notEnabled]
        }
    }

    // MARK: - Accessibility

    override func accessibilityIncrement() {
        setSelectedIndex(currentIndex + 1, animated: true, sendAction: true)
    }

    override func accessibilityDecrement() {
        setSelectedIndex(currentIndex - 1, animated: true, sendAction: true)
    }

    private func updateAccessibilityValue() {
        accessibilityValue = items.isEmpty ? nil : "\(currentIndex + 1) of \(items.count)"
    }
}
