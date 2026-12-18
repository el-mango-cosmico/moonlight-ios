//
//  DuoControlPanel.swift
//  Moonlight
//
//  The tabletop layout of an iPhone Duo stream: video above the fold, controls below.
//

import AVFoundation
import UIKit

/// Covers the whole stream screen, but only its own controls take touches, so the
/// video above the fold keeps receiving them.
@objc final class DuoControlPanel: UIView {
    /// Extra space kept free on each side of the fold, on top of the system's margins
    private static let foldMargin: CGFloat = 8

    /// The fold in this view's coordinates
    @objc var foldFrame = CGRect.zero {
        didSet { setNeedsLayout() }
    }

    private let videoAspectRatio: CGSize
    private let lowerBackground = UIView()

    @objc init(videoWidth: Int, videoHeight: Int) {
        videoAspectRatio = videoWidth > 0 && videoHeight > 0
            ? CGSize(width: videoWidth, height: videoHeight)
            : CGSize(width: 16, height: 9)
        super.init(frame: .zero)

        lowerBackground.backgroundColor = UIColor(red: 0x0E / 255, green: 0x11 / 255, blue: 0x16 / 255, alpha: 1)
        addSubview(lowerBackground)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Where the video goes: aspect-fit and centred above the fold
    @objc func videoFrame(in bounds: CGRect) -> CGRect {
        let above = CGRect(x: bounds.minX, y: bounds.minY,
                           width: bounds.width,
                           height: max(0, foldFrame.minY - Self.foldMargin))
        return AVMakeRect(aspectRatio: videoAspectRatio, insideRect: above)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let top = foldFrame.maxY + Self.foldMargin
        lowerBackground.frame = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        subviews.contains { !$0.isHidden && $0.frame.contains(point) }
    }
}
