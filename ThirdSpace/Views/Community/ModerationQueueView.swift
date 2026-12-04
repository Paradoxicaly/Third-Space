import SwiftUI

/// Moderator queue. Visible only after the backend confirms the moderator role; every action is
/// re-checked server-side (`moderate_place`, `resolve_report`), including the no-self-approval rule.
struct ModerationQueueView: View {
    @ObservedObject var community: CommunityStore
    @State private var pending: [SubmittedPlace] = []
    @State private var pendingPosts: [PlacePost] = []
    @State private var reports: [CommunityReport] = []
    @State private var assessments: [UUID: ModerationAssessment] = [:]
    @State private var error: String?
    @State private var rejecting: SubmittedPlace?
    @State private var note = ""

    var body: some View {
        List {
            Section("Pending places (\(pending.count))") {
                if pending.isEmpty { Text("Nothing waiting.").foregroundStyle(FieldGuide.Palette.secondary) }
                ForEach(pending) { place in
                    VStack(alignment: .leading, spacing: FieldGuide.Spacing.xs) {
                        Text(place.name).font(.headline)
                        Label(place.category.rawValue.capitalized, systemImage: place.category.icon).font(.subheadline)
                        if !place.description.isEmpty { Text(place.description) }
                        if let address = place.address { Label(address, systemImage: "mappin.and.ellipse").font(.subheadline) }
                        Text(String(format: "%.5f, %.5f · submitted %@", place.latitude, place.longitude, place.createdAt.formatted(date: .abbreviated, time: .shortened)))
                            .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
                        if let assessment = assessments[place.id] { TriageNote(assessment: assessment) }
                        HStack {
                            Button { Task { await decide(place, .approved, note: nil) } } label: {
                                Text("Approve").foregroundStyle(FieldGuide.Palette.onAction)
                            }
                                .buttonStyle(.borderedProminent).tint(FieldGuide.Palette.action).frame(minHeight: 44)
                                .accessibilityLabel("Approve \(place.name)")
                            Button("Reject", role: .destructive) { note = ""; rejecting = place }
                                .buttonStyle(.bordered).frame(minHeight: 44)
                                .accessibilityLabel("Reject \(place.name)")
                        }
                    }
                }
            }
            Section("Open reports (\(reports.count))") {
                if reports.isEmpty { Text("No open reports.").foregroundStyle(FieldGuide.Palette.secondary) }
                ForEach(reports) { report in
                    VStack(alignment: .leading, spacing: FieldGuide.Spacing.xs) {
                        Text("\(report.target.type.capitalized) · \(report.reason.label)").font(.headline)
                            .accessibilityIdentifier("report-\(report.target.type)")
                        if !report.details.isEmpty { Text(report.details) }
                        Text("Target \(report.target.id.uuidString.prefix(8)) · \(report.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
                        HStack {
                            if case .review = report.target {
                                Button { Task { await resolve(report, dismiss: false, hide: true) } } label: {
                                    Text("Hide review").foregroundStyle(FieldGuide.Palette.onAction)
                                }.buttonStyle(.borderedProminent).tint(FieldGuide.Palette.action)
                            } else if case .post = report.target {
                                Button { Task { await resolve(report, dismiss: false, hide: true) } } label: {
                                    Text("Hide post").foregroundStyle(FieldGuide.Palette.onAction)
                                }.buttonStyle(.borderedProminent).tint(FieldGuide.Palette.action)
                            } else {
                                Button { Task { await resolve(report, dismiss: false, hide: false) } } label: {
                                    Text("Mark resolved").foregroundStyle(FieldGuide.Palette.onAction)
                                }.buttonStyle(.borderedProminent).tint(FieldGuide.Palette.action)
                            }
                            Button("Dismiss") { Task { await resolve(report, dismiss: true, hide: false) } }.buttonStyle(.bordered)
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            Section("Pending community posts (\(pendingPosts.count))") {
                if pendingPosts.isEmpty { Text("Nothing waiting.").foregroundStyle(FieldGuide.Palette.secondary) }
                ForEach(pendingPosts) { post in
                    VStack(alignment: .leading, spacing: FieldGuide.Spacing.xs) {
                        Label(post.kind.label, systemImage: post.kind.icon).font(.subheadline.weight(.semibold))
                        if let title = post.title { Text(title).font(.headline) }
                        Text(post.body)
                        Text("@\(post.author.username) · \(post.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
                        if let assessment = assessments[post.id] { TriageNote(assessment: assessment) }
                        HStack {
                            Button { Task { await decide(post, .approved) } } label: { Text("Approve").foregroundStyle(FieldGuide.Palette.onAction) }
                                .buttonStyle(.borderedProminent).tint(FieldGuide.Palette.action)
                                .accessibilityLabel("Approve post \(post.title ?? post.kind.label)")
                            Button("Reject", role: .destructive) { Task { await decide(post, .rejected) } }
                                .buttonStyle(.bordered)
                                .accessibilityLabel("Reject post \(post.title ?? post.kind.label)")
                        }
                        .frame(minHeight: 44)
                    }
                }
            }
            if let error { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(FieldGuide.Palette.destructive) }
        }
        .navigationTitle("Moderation")
        .refreshable { await load() }
        .task { await load() }
        .alert("Reject \(rejecting?.name ?? "")?", isPresented: Binding(get: { rejecting != nil }, set: { if !$0 { rejecting = nil } })) {
            TextField("Reason shown to the submitter", text: $note)
            Button("Cancel", role: .cancel) { rejecting = nil }
            Button("Reject", role: .destructive) { if let place = rejecting { Task { await decide(place, .rejected, note: note) } } }
        }
    }

    private func load() async {
        do {
            // Triage is optional: if it cannot be read the queue still loads, unflagged and oldest first.
            let triage = (try? await community.service.moderationAssessments()) ?? []
            assessments = Dictionary(triage.map { ($0.targetID, $0) }, uniquingKeysWith: { first, _ in first })
            pending = ModerationAssessment.triageOrder(try await community.service.pendingSubmissions(), id: \.id, assessments: assessments)
            pendingPosts = ModerationAssessment.triageOrder(try await community.service.pendingPosts(), id: \.id, assessments: assessments)
            reports = try await community.service.openReports()
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func decide(_ place: SubmittedPlace, _ decision: ModerationStatus, note: String?) async {
        do { try await community.service.moderate(placeID: place.id, decision: decision, note: note); rejecting = nil; await load() }
        catch { self.error = error.localizedDescription }
    }

    private func decide(_ post: PlacePost, _ decision: ModerationStatus) async {
        do { try await community.service.moderatePost(id: post.id, decision: decision, note: nil); await load() }
        catch { self.error = error.localizedDescription }
    }

    private func resolve(_ report: CommunityReport, dismiss: Bool, hide: Bool) async {
        do { try await community.service.resolveReport(report.id, dismiss: dismiss, hideReview: hide); await load() }
        catch { self.error = error.localizedDescription }
    }
}

/// Advisory AI triage shown to moderators: word + icon + reason, never colour alone, and never a decision.
struct TriageNote: View {
    let assessment: ModerationAssessment

    var body: some View {
        VStack(alignment: .leading, spacing: FieldGuide.Spacing.xxs) {
            Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(color)
            if let reason = assessment.reason, !reason.isEmpty { Text(reason).font(.footnote) }
            if !assessment.categories.isEmpty {
                Text(assessment.categories.map { $0.replacingOccurrences(of: "_", with: " ") }.joined(separator: ", "))
                    .font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
            }
            Text("Automated suggestion only. You decide.").font(.footnote).foregroundStyle(FieldGuide.Palette.secondary)
        }
        .padding(FieldGuide.Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FieldGuide.Palette.canvas, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(FieldGuide.Palette.divider, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("triage-\(assessment.targetID.uuidString)")
    }

    private var title: String {
        switch assessment.outcome {
        case .unsupportedLanguage: return "AI triage: not checked (not English)"
        case .failed: return "AI triage: not checked"
        case .assessed:
            switch assessment.risk {
            case .high: return "AI triage: high risk"
            case .medium: return "AI triage: medium risk"
            case .low, nil: return "AI triage: no issues flagged"
            }
        }
    }

    private var icon: String {
        guard assessment.outcome == .assessed else { return "questionmark.circle" }
        switch assessment.risk {
        case .high: return "exclamationmark.octagon"
        case .medium: return "exclamationmark.triangle"
        case .low, nil: return "checkmark.circle"
        }
    }

    private var color: Color {
        guard assessment.outcome == .assessed else { return FieldGuide.Palette.secondary }
        switch assessment.risk {
        case .high: return FieldGuide.Palette.destructive
        case .medium: return FieldGuide.Palette.warning
        case .low, nil: return FieldGuide.Palette.secondary
        }
    }
}

/// Submission status as word + icon + colour, never colour alone.
struct ModerationStatusLabel: View {
    let status: ModerationStatus
    var body: some View {
        switch status {
        case .pending: Label("Pending review", systemImage: "clock").foregroundStyle(FieldGuide.Palette.warning)
        case .approved: Label("Approved", systemImage: "checkmark.circle").foregroundStyle(FieldGuide.Palette.action)
        case .rejected: Label("Not approved", systemImage: "xmark.circle").foregroundStyle(FieldGuide.Palette.destructive)
        }
    }
}
