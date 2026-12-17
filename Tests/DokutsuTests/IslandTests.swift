import XCTest
import SwiftUI
@testable import Dokutsu

final class IslandTests: XCTestCase {
    func testPreviewCloseIsNotADismissal() {
        let model = IslandModel()
        model.expanded = true
        model.userPinned = true
        model.tab = .timer
        model.previewExpansion(false)
        XCTAssertFalse(model.expanded)
        XCTAssertTrue(model.userPinned)
        model.previewExpansion(true)
        XCTAssertTrue(model.heldOpen)
        model.expanded = false
        XCTAssertFalse(model.userPinned)
    }

    func testExplicitDismissalDuringClosedPreviewClearsPin() {
        let model = IslandModel()
        model.expanded = true
        model.userPinned = true
        model.previewExpansion(false)
        model.expanded = false // e.g. full-screen quiet mode starts
        XCTAssertFalse(model.heldOpen)
    }

    func testEveryBuiltInCanBeFoundByNameAndID() {
        XCTAssertEqual(Theme.builtIns.count, 16)
        XCTAssertEqual(Theme.scenes.count, 14)
        let themes = Theme.builtIns + Theme.scenes
        XCTAssertEqual(Set(themes.map(\.id)).count, themes.count)
        for theme in themes {
            let section = theme.scene == nil ? "Theme" : "Scenes"
            XCTAssertTrue(SettingsIndex.search(theme.name).contains { $0.section == section }, theme.name)
            if let scene = theme.scene { XCTAssertEqual(theme.id, "scene-" + scene) }
        }
    }

    func testTextContrastAcrossThemes() {
        for theme in Theme.builtIns + Theme.scenes {
            let style = IslandStyle(theme: theme, accent: theme.accent.color, fontDesign: .default)
            // Brightest possible background under a 60% black scrim: a white pixel becomes #666.
            let background = style.variableBackdrop ? RGBA(hex: "666666") : theme.background
            for ink in [style.text, style.secondary, style.accentText] {
                let c = RGBA(ink)
                let visible = RGBA(r: c.r * c.a + background.r * (1 - c.a),
                                   g: c.g * c.a + background.g * (1 - c.a),
                                   b: c.b * c.a + background.b * (1 - c.a))
                XCTAssertGreaterThanOrEqual(visible.contrast(with: background), 4.5, theme.name)
            }
            XCTAssertGreaterThanOrEqual(RGBA(style.onAccent).contrast(with: theme.accent), 4.5, theme.name)
        }
    }

    func testSumiAndShuAccentsContrastWithThemeBackgrounds() throws {
        for id in ["sumi", "washi", "scene-torii", "scene-lantern"] {
            let theme = try XCTUnwrap((Theme.builtIns + Theme.scenes).first { $0.id == id }, id)
            XCTAssertGreaterThanOrEqual(theme.accent.contrast(with: theme.background), 4.5, theme.name)
        }
    }

    func testLowContrastAccentCannotHideLyrics() {
        for theme in Theme.builtIns + Theme.scenes {
            let style = IslandStyle(theme: theme, accent: theme.background.color, fontDesign: .default)
            XCTAssertEqual(style.accentText, style.text, theme.name)
        }
    }
}
