import XCTest

final class AquarioUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    @MainActor func testAquariumNavigationAndPartialReading() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let suffix = UUID().uuidString.prefix(4)
        let planted = "Plantado \(suffix)"
        let reef = "Recife \(suffix)"

        create(in: app, name: planted, volume: "250")
        let plan = app.buttons["Planejar fauna"]
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        plan.tap()
        XCTAssertTrue(app.navigationBars["Fauna"].waitForExistence(timeout: 5))
        app.navigationBars["Fauna"].buttons.firstMatch.tap()
        app.buttons["Iniciar ciclagem"].tap()
        reveal(app.buttons["Começar acompanhamento"], in: app).tap()
        reveal(app.buttons["Iniciar teste de verificação"], in: app).tap()
        reveal(app.buttons["Confirmar conclusão"], in: app).tap()
        XCTAssertTrue(app.buttons["Concluir ciclagem"].waitForExistence(timeout: 5))
        app.buttons["Concluir ciclagem"].tap()
        XCTAssertTrue(app.buttons["Registrar teste"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Confirmar conclusão"].exists)

        if !app.buttons["Registrar teste"].isHittable { app.swipeDown() }
        app.buttons["Registrar teste"].tap()
        XCTAssertTrue(app.navigationBars["Teste da água"].waitForExistence(timeout: 5))
        app.buttons["reading-kind-pH"].tap()
        app.buttons["Valor"].tap()
        let ph = app.textFields["reading-value-pH"]
        ph.tap()
        ph.typeText("7,2")
        app.buttons["Salvar"].tap()
        XCTAssertTrue(reveal(reading(in: app), in: app).isHittable)

        app.navigationBars.buttons["Meus aquários"].tap()
        create(in: app, name: reef, volume: "120", type: "Recife")
        app.tabBars.buttons["Água"].tap()
        XCTAssertFalse(reading(in: app).exists)
        app.navigationBars.buttons["Meus aquários"].tap()
        XCTAssertTrue(app.buttons["aquarium-\(reef)"].exists)
        XCTAssertTrue(app.buttons["aquarium-\(planted)"].exists)
        app.buttons["aquarium-\(planted)"].tap()
        XCTAssertTrue(reveal(reading(in: app), in: app).isHittable)
    }

    @MainActor func testRecurringTaskWithDarkModeAndLargerText() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-appearance", "Escuro", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        create(in: app, name: "Rotina \(UUID().uuidString.prefix(4))", volume: "100")
        app.tabBars.buttons["Agenda"].tap()
        app.buttons["new-task"].tap()
        app.buttons["Outra tarefa"].tap()
        let name = app.textFields["Nome"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Limpar o filtro")
        app.buttons["task-repeat"].tap()
        app.buttons["Semanalmente"].tap()
        app.buttons["Salvar"].tap()
        let actions = app.buttons["Ações de Limpar o filtro"]
        reveal(actions, in: app).tap()
        app.buttons["Concluir"].tap()
        XCTAssertTrue(app.navigationBars["Concluir tarefa"].waitForExistence(timeout: 5))
        app.buttons["Salvar"].tap()
        let undo = reveal(app.buttons["Desmarcar Limpar o filtro"], in: app)
        XCTAssertFalse(actions.exists)
        undo.tap()
        XCTAssertTrue(reveal(actions, in: app).isHittable)
        XCTAssertFalse(undo.exists)
    }

    @MainActor func testScheduledWaterTestRequiresSelectedParameters() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        create(in: app, name: "Teste programado", volume: "100")
        app.tabBars.buttons["Agenda"].tap()
        app.buttons["new-task"].tap()
        app.buttons["Teste de água"].tap()
        let save = app.buttons["Salvar"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        reveal(app.switches["pH"], in: app).tap()
        reveal(app.switches["Nitrito"], in: app).tap()
        save.tap()

        reveal(app.buttons["Concluir Teste de água"], in: app).tap()
        XCTAssertTrue(app.navigationBars["Teste da água"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["reading-kind-Temperatura"].exists)
        for parameter in ["pH", "Nitrito"] {
            app.buttons["reading-kind-\(parameter)"].tap()
            app.buttons["Indetectável"].tap()
            XCTAssertEqual(save.isEnabled, parameter == "Nitrito")
        }
        save.tap()
        XCTAssertTrue(reveal(app.buttons["Abrir teste de Teste de água"], in: app).isHittable)
    }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        for _ in 0..<6 {
            if element.isHittable { return element }
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        return element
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
