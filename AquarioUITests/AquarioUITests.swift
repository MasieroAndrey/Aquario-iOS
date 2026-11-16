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

        create(in: app, name: planted, length: "100", width: "50", height: "50", volume: "250")
        XCTAssertFalse(app.staticTexts["today-title"].exists)
        let todayDate = app.staticTexts["today-date"]
        XCTAssertTrue(todayDate.exists)
        XCTAssertGreaterThan(todayDate.frame.minY, app.buttons["tank-switcher"].frame.maxY)
        XCTAssertTrue(app.buttons["Semana anterior"].exists)
        XCTAssertEqual(app.tabBars.count, 0)

        let plan = app.buttons["Planejar fauna"]
        XCTAssertTrue(plan.waitForExistence(timeout: 5))
        reveal(plan, in: app).tap()
        XCTAssertTrue(app.navigationBars["Fauna"].waitForExistence(timeout: 5))
        app.navigationBars["Fauna"].buttons.firstMatch.tap()
        reveal(app.buttons["Iniciar ciclagem"], in: app).tap()
        reveal(app.buttons["Começar acompanhamento"], in: app).tap()
        reveal(app.buttons["Iniciar teste de verificação"], in: app).tap()
        reveal(app.buttons["Confirmar conclusão"], in: app).tap()
        XCTAssertTrue(app.buttons["Concluir ciclagem"].waitForExistence(timeout: 5))
        app.buttons["Concluir ciclagem"].tap()
        XCTAssertFalse(app.buttons["quick-water-test"].exists)
        XCTAssertFalse(app.buttons["Confirmar conclusão"].exists)

        XCTAssertFalse(app.buttons["tank-tab-Água"].exists)
        app.buttons["home-add"].tap()
        app.buttons["Registrar teste da água"].tap()
        XCTAssertTrue(app.navigationBars["Teste da água"].waitForExistence(timeout: 5))
        let ph = reveal(app.textFields["reading-value-pH"], in: app)
        ph.tap()
        ph.typeText("7,2")
        app.buttons["Salvar"].tap()

        for _ in 0..<4 where !app.buttons["Semana anterior"].isHittable { app.swipeDown() }
        let monthTitle = app.buttons["calendar-month-title"]
        let selectedDate = todayDate.label
        let initialMonth = monthTitle.label
        monthTitle.tap()
        XCTAssertTrue(app.buttons["Mês anterior"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["calendar-day-1"].isHittable)
        XCTAssertLessThan(app.buttons["calendar-day-1"].frame.midY, app.buttons["calendar-day-8"].frame.midY)
        app.buttons["Próximo mês"].tap()
        XCTAssertNotEqual(monthTitle.label, initialMonth)
        XCTAssertNotEqual(todayDate.label, selectedDate)
        XCTAssertTrue(app.buttons["calendar-day-1"].isHittable)
        monthTitle.tap()
        app.buttons["Voltar para hoje"].tap()
        XCTAssertEqual(todayDate.label, selectedDate)
        app.buttons["Semana anterior"].tap()
        XCTAssertNotEqual(todayDate.label, selectedDate)
        XCTAssertTrue(app.buttons["Voltar para hoje"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["daily-water-empty"].exists)
        app.buttons["Voltar para hoje"].tap()
        XCTAssertEqual(todayDate.label, selectedDate)
        reveal(app.buttons["daily-parameter-pH"], in: app).tap()
        XCTAssertTrue(app.navigationBars["pH"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Evolução"].exists)
        XCTAssertTrue(reveal(reading(in: app), in: app).isHittable)
        app.navigationBars["pH"].buttons["Concluir"].tap()

        app.buttons["tank-switcher"].tap()
        app.buttons["Meus aquários"].tap()
        create(in: app, name: reef, length: "60", width: "40", height: "50", volume: "120", type: "Recife")
        XCTAssertTrue(app.descendants(matching: .any)["daily-water-empty"].exists)
        XCTAssertFalse(reading(in: app).exists)
        app.buttons["tank-switcher"].tap()
        app.buttons["Meus aquários"].tap()
        XCTAssertTrue(app.buttons["aquarium-\(reef)"].exists)
        XCTAssertTrue(app.buttons["aquarium-\(planted)"].exists)
        app.buttons["aquarium-\(planted)"].tap()
        reveal(app.buttons["daily-parameter-pH"], in: app).tap()
        XCTAssertTrue(app.navigationBars["pH"].waitForExistence(timeout: 5))
        XCTAssertTrue(reveal(reading(in: app), in: app).isHittable)
    }

    @MainActor func testRemovingAquariumFromListRequiresConfirmation() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        let name = "Remover \(UUID().uuidString.prefix(4))"
        create(in: app, name: name)
        app.buttons["tank-switcher"].tap()
        app.buttons["Meus aquários"].tap()

        let aquarium = app.buttons["aquarium-\(name)"]
        XCTAssertTrue(aquarium.waitForExistence(timeout: 5))
        aquarium.swipeLeft()
        let remove = app.buttons["Remover"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        XCTAssertTrue(aquarium.exists)
        remove.tap()
        let confirmation = app.alerts["Remover aquário?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Cancelar"].tap()
        XCTAssertTrue(aquarium.exists)

        if !remove.isHittable { aquarium.swipeLeft() }
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Remover"].tap()
        XCTAssertTrue(aquarium.waitForNonExistence(timeout: 5))
    }

    @MainActor func testDemoMarineFishOpensGroupDetails() {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-aquariums"]
        app.launch()

        let reef = app.buttons["aquarium-Recife da sala"]
        XCTAssertTrue(reef.waitForExistence(timeout: 5))
        reveal(reef, in: app).tap()
        app.buttons["tank-tab-Aquário"].tap()
        reveal(app.buttons["open-fauna"], in: app).tap()

        let fish = app.buttons["fauna-group-Peixe-palhaço ocellaris"]
        XCTAssertTrue(fish.waitForExistence(timeout: 5))
        fish.tap()
        XCTAssertTrue(app.buttons["Registrar movimentação"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Editar grupo"].exists)
    }

    @MainActor func testRecurringTaskWithDarkModeAndLargerText() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-appearance", "Escuro", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
        app.launch()
        create(in: app, name: "Rotina \(UUID().uuidString.prefix(4))")
        XCTAssertFalse(app.buttons["tank-tab-Agenda"].exists)
        XCTAssertFalse(app.buttons["Abrir Agenda"].exists)
        app.buttons["home-add"].tap()
        app.buttons["Adicionar cuidado"].tap()
        let name = app.textFields["Nome"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Limpar o filtro")
        reveal(app.buttons["task-repeat"], in: app).tap()
        app.buttons["Semanalmente"].tap()
        app.buttons["Salvar"].tap()
        let actions = app.buttons["care-task-Limpar o filtro"]
        let visibleActions = reveal(actions, in: app)
        XCTAssertFalse(app.staticTexts["Cuidados do dia"].exists)
        visibleActions.tap()
        app.buttons["Concluir"].tap()
        XCTAssertTrue(app.navigationBars["Concluir tarefa"].waitForExistence(timeout: 5))
        app.buttons["Salvar"].tap()
        let logged = app.buttons["care-log-Limpar o filtro"]
        XCTAssertFalse(actions.exists)
        reveal(logged, in: app).tap()
        app.buttons["Desfazer registro"].tap()
        reveal(actions, in: app).tap()
        app.buttons["Remover programação"].tap()
        app.alerts["Remover item?"].buttons["Remover"].tap()
        XCTAssertFalse(actions.exists)
        XCTAssertFalse(logged.exists)
    }

    @MainActor func testScheduledWaterTestRequiresSelectedParameters() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        create(in: app, name: "Teste programado")
        XCTAssertFalse(app.buttons["tank-tab-Agenda"].exists)
        app.buttons["home-add"].tap()
        app.buttons["Agendar teste da água"].tap()
        let save = app.buttons["Salvar"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        reveal(app.switches["pH"], in: app).tap()
        reveal(app.switches["Nitrito"], in: app).tap()
        save.tap()

        XCTAssertTrue(reveal(app.staticTexts["Testes"], in: app).isHittable)
        reveal(app.buttons["care-task-Teste de água"], in: app).tap()
        app.buttons["Concluir"].tap()
        XCTAssertTrue(app.navigationBars["Teste da água"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["reading-kind-Temperatura"].exists)
        for parameter in ["pH", "Nitrito"] {
            app.buttons["reading-kind-\(parameter)"].tap()
            app.buttons["Indetectável"].tap()
            XCTAssertEqual(save.isEnabled, parameter == "Nitrito")
        }
        save.tap()
        XCTAssertTrue(reveal(app.buttons["care-log-Teste de água"], in: app).isHittable)

        let completedCare = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Teste de água", "Concluída")
        ).firstMatch
        XCTAssertTrue(reveal(completedCare, in: app).isHittable)
        for _ in 0..<4 where !app.buttons["Semana anterior"].isHittable { app.swipeDown() }
        let nitrite = app.buttons["daily-parameter-Nitrito"]
        XCTAssertTrue(nitrite.label.contains("0 mg/L"))
        app.buttons["Semana anterior"].tap()
        XCTAssertFalse(completedCare.exists)
        for category in ["Alimentação", "Testes", "Medicações", "Outros"] {
            XCTAssertFalse(app.staticTexts[category].exists)
        }
        XCTAssertTrue(reveal(app.descendants(matching: .any)["care-empty-TPA"], in: app).isHittable)
    }

    @MainActor func testMedicationFromTopMenuAndWaterChangeFromAquarium() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launch()
        create(in: app, name: "Cuidados por tipo")

        XCTAssertFalse(app.staticTexts["Medicações"].exists)
        app.buttons["home-add"].tap()
        app.buttons["Adicionar medicação"].tap()
        XCTAssertTrue(app.navigationBars["Medicação"].waitForExistence(timeout: 5))
        let medication = app.textFields["Nome da medicação"]
        medication.tap()
        medication.typeText("Medicação de teste")
        app.buttons["Salvar"].tap()
        XCTAssertTrue(reveal(app.buttons["care-task-Medicação de teste"], in: app).isHittable)

        app.buttons["tank-tab-Aquário"].tap()
        reveal(app.buttons["open-tpa-schedule"], in: app).tap()
        let schedule = app.navigationBars["Programação de TPA"]
        XCTAssertTrue(schedule.waitForExistence(timeout: 5))
        schedule.buttons["Programar TPA"].tap()
        XCTAssertTrue(app.navigationBars["Programar TPA"].waitForExistence(timeout: 5))
        let percent = app.textFields["Percentual de água a trocar"]
        percent.tap()
        percent.typeText("25")
        app.buttons["Salvar"].tap()
        schedule.buttons.firstMatch.tap()

        app.buttons["tank-tab-Início"].tap()
        let waterChange = app.buttons["care-task-TPA"]
        for _ in 0..<5 where !waterChange.isHittable { app.swipeDown() }
        XCTAssertTrue(waterChange.isHittable)
        XCTAssertGreaterThan(waterChange.frame.minY, app.staticTexts["today-date"].frame.maxY)
        XCTAssertLessThan(waterChange.frame.maxY, app.staticTexts["Parâmetros da água"].frame.minY)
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

    @MainActor private func create(in app: XCUIApplication, name: String, length: String = "50",
                                   width: String = "40", height: String = "50", volume: String = "100",
                                   type: String? = nil) {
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
        let save = app.buttons["Salvar"]
        XCTAssertFalse(save.isEnabled)
        for (label, value) in [("Comprimento (cm)", length), ("Largura (cm)", width), ("Altura (cm)", height)] {
            let field = reveal(app.textFields[label], in: app)
            field.tap()
            field.typeText(value)
        }
        XCTAssertTrue(app.staticTexts["\(volume) L"].exists)
        save.tap()
        XCTAssertTrue(app.buttons["tank-tab-Início"].waitForExistence(timeout: 5), app.debugDescription)
    }
}
