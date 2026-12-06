//
//  EditorRegistry.swift
//  NotePadLite
//
//  Created by Kanishka Choudhury on 28/09/25.
//

import Foundation
import AppKit

/// Lightweight protocol the editor exposes so search/replace logic can operate on it.
@MainActor
protocol EditorProxy: AnyObject {
    var text: String { get }
    func select(range: NSRange)
    func replace(range: NSRange, with: String)
    func setText(_ text: String)
}

/// Singleton registry that holds the currently-active editor proxy (weak).
@MainActor
final class EditorRegistry {
    static let shared = EditorRegistry()
    private init() {}

    weak var current: EditorProxy?
}
