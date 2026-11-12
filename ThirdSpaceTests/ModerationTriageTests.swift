import XCTest
@testable import ThirdSpace

/// AI triage is advisory: it is visible to moderators only, never decides anything, and only reorders the queue.
final class ModerationTriageTests: XCTestCase {
    private var root: URL!
    private let catalog = Place.syntheticUITestFixtures

    override func setUp() {
        super.setUp()
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: root); super.tearDown() }

    private func service() -> InMemoryCommunityService {
        InMemoryCommunityService(url: root.appendingPathComponent("community.json"), catalogPlaces: catalog)
    }
    private func draft(_ name: String, _ description: String) -> PlaceSubmissionDraft {
        PlaceSubmissionDraft(name: name, category: .study, description: description, location: GeoPoint(latitude: 34.05, longitude: -118.24)!,
                             address: PlaceAddress(street: "1 Test St", city: "Los Angeles", region: "CA", postalCode: "90012", country: "United States"))
    }
    private func assessment(_ id: UUID, _ outcome: ModerationAssessment.Outcome, _ risk: ModerationAssessment.Risk?) -> ModerationAssessment {
        ModerationAssessment(id: UUID(), targetType: .place, targetID: id, outcome: outcome, risk: risk, categories: [], reason: nil,
                             model: "test", createdAt: Date(timeIntervalSince1970: 0))
    }

    func testMembersCannotReadAssessmentsAndModeratorsSeeSyntheticFlag() async throws {
        let backend = service()
        _ = try await backend.signUp(email: "member@test.example", password: "secret1", username: "triage_member")
        let flagged = try await backend.submitPlace(draft("Flagged Nook", "Great deals! \(InMemoryCommunityService.syntheticHighRiskMarker)"))
        let plain = try await backend.submitPlace(draft("Plain Nook", "Quiet corner"))
        do { _ = try await backend.moderationAssessments(); XCTFail("Member read AI triage") } catch CommunityError.forbidden {}

        _ = try await backend.signIn(email: InMemoryCommunityService.moderatorEmail, password: InMemoryCommunityService.testPassword)
        let byTarget = Dictionary(uniqueKeysWithValues: try await backend.moderationAssessments().map { ($0.targetID, $0) })
        XCTAssertEqual(byTarget[flagged.id]?.risk, .high)
        XCTAssertEqual(byTarget[plain.id]?.risk, .low)
        // Triage never changes status: both remain pending for a human decision.
        let pending = try await backend.pendingSubmissions()
        XCTAssertEqual(Set(pending.map(\.id)), [flagged.id, plain.id])
    }

    func testTriageOrderRaisesHighThenMediumAndKeepsAgeOrderOtherwise() {
        let ids = (0..<5).map { _ in UUID() }
        let assessments: [UUID: ModerationAssessment] = [
            ids[1]: assessment(ids[1], .assessed, .low),
            ids[2]: assessment(ids[2], .assessed, .medium),
            ids[3]: assessment(ids[3], .assessed, .high),
            ids[4]: assessment(ids[4], .unsupportedLanguage, nil),
        ]
        let ordered = ModerationAssessment.triageOrder(ids, id: { $0 }, assessments: assessments)
        XCTAssertEqual(ordered, [ids[3], ids[2], ids[0], ids[1], ids[4]])
    }

    func testOnlyAssessedEnglishContentCarriesARisk() {
        let id = UUID()
        XCTAssertEqual(assessment(id, .assessed, .high).triageRank, 0)
        // A non-English or failed assessment never raises or lowers an item.
        XCTAssertEqual(assessment(id, .unsupportedLanguage, .high).triageRank, 2)
        XCTAssertEqual(assessment(id, .failed, nil).triageRank, 2)
    }

    func testDecodesServerRow() throws {
        let json = """
        {"id":"7F1C3A52-0B1E-4D53-9E55-0E4B2C6F0A11","target_type":"place_post","target_id":"0B6E8F6A-3C1D-4E39-8A3B-6C1B2A9D4E77",
         "outcome":"unsupported_language","risk":null,"categories":[],"reason":null,"model":"claude-haiku-5-5","created_at":"2026-11-10T12:00:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let row = try decoder.decode(ModerationAssessment.self, from: Data(json.utf8))
        XCTAssertEqual(row.targetType, .placePost)
        XCTAssertEqual(row.outcome, .unsupportedLanguage)
        XCTAssertNil(row.risk)
    }
}
