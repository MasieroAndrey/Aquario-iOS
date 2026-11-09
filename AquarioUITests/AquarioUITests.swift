import XCTest

final class AquarioUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor func testAquariumNavigationAndPartialReading() {
        let app = XCUIApplication()
        app.launch()
        let suffix = UUID().uuidString.prefix(4)
        let planted = "Plantado \(suffix)"
        let reef = "Recife \(suffix)"

        create(in: app, name: planted, volume: "250")
        XCTAssertTrue(app.buttons["Planejar fauna"].waitForExistence(timeout: 5))
        app.buttons["Iniciar ciclagem"].tap()
        app.buttons["Começar acompanhamento"].tap()
        app.buttons["Iniciar teste de verificação"].tap()
        app.buttons["Confirmar conclusão"].tap()
        XCTAssertTrue(app.buttons["Concluir ciclagem"].waitForExistence(timeout: 5))
        app.buttons["Concluir ciclagem"].tap()
        XCTAssertTrue(app.buttons["Registrar teste"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Confirmar conclusão"].exists)

        app.buttons["Registrar teste"].tap()
        XCTAssertTrue(app.navigationBars["Teste da água"].waitForExistence(timeout: 5))
        app.buttons["reading-kind-pH"].tap()
        app.buttons["Valor"].tap()
        let ph = app.textFields["reading-value-pH"]
        ph.tap()
        ph.typeText("7,2")
        app.buttons["Salvar"].tap()
        XCTAssertTrue(reading(in: app).waitForExistence(timeout: 5))

        app.navigationBars.buttons["Meus aquários"].tap()
        create(in: app, name: reef, volume: "120", type: "Recife")
        app.tabBars.buttons["Água"].tap()
        XCTAssertFalse(reading(in: app).exists)
        app.navigationBars.buttons["Meus aquários"].tap()
        XCTAssertTrue(app.buttons["aquarium-\(reef)"].exists)
        XCTAssertTrue(app.buttons["aquarium-\(planted)"].exists)
        app.buttons["aquarium-\(planted)"].tap()
        XCTAssertTrue(reading(in: app).waitForExistence(timeout: 5))
    }

    @MainActor func testRecurringTaskWithDarkModeAndLargerText() {
        let app = XCUIApplication()
        app.launchArguments = ["-appearance", "Escuro", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        create(in: app, name: "Rotina \(UUID().uuidString.prefix(4))", volume: "100")
        app.tabBars.buttons["Agenda"].tap()
        app.buttons["Nova tarefa"].tap()
        let name = app.textFields["Nome"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Limpar o filtro")
        app.buttons["task-repeat"].tap()
        app.buttons["Semanalmente"].tap()
        app.buttons["Salvar"].tap()
        let actions = app.buttons["Ações de Limpar o filtro"]
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        actions.tap()
        app.buttons["Concluir"].tap()
        XCTAssertTrue(app.navigationBars["Concluir tarefa"].waitForExistence(timeout: 5))
        app.buttons["Salvar"].tap()
        XCTAssertTrue(actions.waitForExistence(timeout: 5))
        let completed = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Concluída")).firstMatch
        XCTAssertTrue(completed.waitForExistence(timeout: 5))
    }

    @MainActor private func reading(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value == %@", "7,2", "7,2")).firstMatch
    }

    @MainActor private func create(in app: XCUIApplication, name: String, volume: String, type: String? = nil) {
        XCTAssertTrue(app.navigationBars["Meus aquários"].waitForExistence(timeout: 5))
        app.buttons["Cadastrar aquário"].tap()
        let nameField = app.textFields["Nome"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        if let type {
            app.buttons["tank-kind"].tap()
            app.buttons[type].tap()
        }
        let volumeField = app.textFields["Volume bruto (L)"]
        volumeField.tap()
        volumeField.typeText(volume)
        app.buttons["Salvar"].tap()
        XCTAssertTrue(app.tabBars.buttons["Hoje"].waitForExistence(timeout: 5), app.debugDescription)
    }
}
