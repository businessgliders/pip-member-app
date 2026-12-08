import Foundation
import Supabase

/// Thin wrapper around the studio's Supabase reads and RPCs.
/// Contains no business rules — the database enforces everything.
nonisolated struct StudioService: Sendable {
    private var client: SupabaseClient { SupabaseService.client }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(type, from: data)
    }

    // MARK: Reads

    func schedule(from: Date, to: Date) async throws -> [ScheduleSession] {
        let params = ScheduleParams(
            p_location_id: StudioConstants.locationId,
            p_from: StudioTime.isoString(from),
            p_to: StudioTime.isoString(to)
        )
        let response = try await client.rpc("get_schedule", params: params).execute()
        return try decode([ScheduleSession].self, from: response.data)
    }

    func takenStations(sessionId: String) async throws -> [TakenStation] {
        let response = try await client
            .rpc("get_taken_stations", params: SessionParams(p_session_id: sessionId))
            .execute()
        return try decode([TakenStation].self, from: response.data)
    }

    func stations() async throws -> [Station] {
        let response = try await client
            .from("stations")
            .select("id, number, row_num, col_num, is_active")
            .eq("location_id", value: StudioConstants.locationId)
            .execute()
        return try decode([Station].self, from: response.data)
    }

    func settings() async throws -> StudioSettings {
        let response = try await client
            .from("studio_settings")
            .select("member_booking_horizon_days, week_start_day, cancellation_window_minutes")
            .eq("location_id", value: StudioConstants.locationId)
            .single()
            .execute()
        return try decode(StudioSettings.self, from: response.data)
    }

    func credits() async throws -> Credits? {
        let response = try await client
            .rpc("get_my_credits", params: OrganizationParams(p_organization_id: StudioConstants.organizationId))
            .execute()
        if let rows = try? decode([Credits].self, from: response.data) {
            return rows.first
        }
        return try decode(Credits.self, from: response.data)
    }

    /// What this member can buy, already filtered by the database (intro offers, eligibility).
    func shopProducts() async throws -> [ShopProduct] {
        let response = try await client
            .rpc("get_shop_products", params: OrganizationParams(p_organization_id: StudioConstants.organizationId))
            .execute()
        return try decode([ShopProduct].self, from: response.data)
    }

    /// The member's own usage and the database's suggestion for what to buy next.
    func shopInsights() async throws -> ShopInsights? {
        let response = try await client
            .rpc("get_shop_insights", params: OrganizationParams(p_organization_id: StudioConstants.organizationId))
            .execute()
        if let rows = try? decode([ShopInsights].self, from: response.data) {
            return rows.first
        }
        return try decode(ShopInsights.self, from: response.data)
    }

    /// "Same time next week?", their usual classes, and this month's plan usage.
    func myRhythm() async throws -> MemberRhythm? {
        let response = try await client
            .rpc("get_my_rhythm", params: OrganizationParams(p_organization_id: StudioConstants.organizationId))
            .execute()
        if let rows = try? decode([MemberRhythm].self, from: response.data) {
            return rows.first
        }
        return try decode(MemberRhythm.self, from: response.data)
    }

    /// Recent bookings per class type at the studio (counts only), for ordering Explore Classes.
    func classPopularity() async throws -> [ClassPopularity] {
        let response = try await client
            .rpc("get_class_popularity", params: LocationParams(p_location_id: StudioConstants.locationId))
            .execute()
        return try decode([ClassPopularity].self, from: response.data)
    }

    /// Studio merch (picked up at the studio).
    func merchProducts() async throws -> [MerchProduct] {
        let response = try await client
            .rpc("get_merch_products", params: OrganizationParams(p_organization_id: StudioConstants.organizationId))
            .execute()
        return try decode([MerchProduct].self, from: response.data)
    }

    /// The signed-in member's profile (one row).
    func profile() async throws -> MemberProfile? {
        let response = try await client.rpc("get_my_profile").execute()
        if let rows = try? decode([MemberProfile].self, from: response.data) {
            return rows.first
        }
        return try decode(MemberProfile.self, from: response.data)
    }

    func bookings() async throws -> [Booking] {
        let response = try await client
            .from("bookings")
            .select("id, status, station_id, class_session_id, booked_at, class_sessions(starts_at, ends_at, class_types(name, level))")
            .eq("status", value: "booked")
            .execute()
        let rows = try decode([Booking].self, from: response.data)
        return rows.sorted { $0.startDate < $1.startDate }
    }

    /// Class descriptions for "What to Expect" (read-only, cached by the store).
    func classTypes() async throws -> [ClassTypeInfo] {
        let response = try await client
            .from("class_types")
            .select("id, description")
            .execute()
        return try decode([ClassTypeInfo].self, from: response.data)
    }

    /// Live Home banners (RLS returns only live rows), in display order.
    func banners() async throws -> [HomeBanner] {
        let response = try await client
            .from("home_banners")
            .select("id, sort_order, image_path, fallback_asset, headline, subtitle, button_label, action_type, action_value")
            .order("sort_order")
            .execute()
        return try decode([HomeBanner].self, from: response.data)
    }

    /// Live "Studio news" cards (RLS returns only live rows), in display order.
    func homeCards() async throws -> [HomeCard] {
        let response = try await client
            .from("home_cards")
            .select("id, kind, sort_order, event_at, image_path, fallback_asset, headline, subtitle, action_type, action_value")
            .order("sort_order")
            .execute()
        return try decode([HomeCard].self, from: response.data)
    }

    /// Short-lived link to a private member photo.
    func signedPhotoURL(path: String) async throws -> URL {
        try await client.storage.from("avatars").createSignedURL(path: path, expiresIn: 3600)
    }

    // MARK: Profile writes

    func updateProfile(firstName: String, lastName: String, marketing: Bool) async throws {
        _ = try await client
            .rpc("update_my_profile", params: NameParams(
                p_first_name: firstName,
                p_last_name: lastName,
                p_email_marketing: marketing,
                p_sms_marketing: marketing
            ))
            .execute()
    }

    /// `birthday` is yyyy-MM-dd.
    func updateBirthday(_ birthday: String) async throws {
        _ = try await client
            .rpc("update_my_profile", params: BirthdayParams(p_birthday: birthday))
            .execute()
    }

    /// Uploads a JPEG to `avatars/{uid}/avatar.jpg` and records it on the profile. Returns the path.
    func uploadPhoto(_ jpeg: Data, userId: UUID) async throws -> String {
        let path = "\(userId.uuidString.lowercased())/avatar.jpg"
        _ = try await client.storage.from("avatars").upload(
            path,
            data: jpeg,
            options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: true)
        )
        _ = try await client.rpc("set_my_photo", params: PhotoParams(p_path: path)).execute()
        return path
    }

    // MARK: Writes (RPC only)

    func bookClass(sessionId: String, stationId: String) async throws {
        _ = try await client
            .rpc("book_class", params: BookParams(p_session_id: sessionId, p_station_id: stationId))
            .execute()
    }

    /// Returns the resulting status: "cancelled" or "late_cancelled".
    func cancelBooking(bookingId: String) async throws -> String {
        let response = try await client
            .rpc("cancel_booking", params: CancelParams(p_booking_id: bookingId, p_waive_penalty: false))
            .execute()
        if let status = try? decode(String.self, from: response.data) {
            return status
        }
        let raw = String(data: response.data, encoding: .utf8) ?? ""
        return raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"[]{} \n"))
    }

    func changeReformer(bookingId: String, stationId: String) async throws {
        _ = try await client
            .rpc("change_reformer", params: ChangeParams(p_booking_id: bookingId, p_station_id: stationId))
            .execute()
    }

    func joinWaitlist(sessionId: String) async throws {
        _ = try await client
            .rpc("join_waitlist", params: WaitlistParams(p_session_id: sessionId))
            .execute()
    }

    func leaveWaitlist(entryId: String) async throws {
        _ = try await client
            .rpc("leave_waitlist", params: LeaveWaitlistParams(p_entry_id: entryId))
            .execute()
    }
}

/// Runs an async throwing operation and captures its outcome, so reads can run concurrently.
nonisolated func captureResult<T: Sendable>(_ operation: @Sendable () async throws -> T) async -> Result<T, any Error> {
    do {
        return .success(try await operation())
    } catch {
        return .failure(error)
    }
}

// MARK: - RPC params

nonisolated private struct ScheduleParams: Encodable, Sendable {
    let p_location_id: String
    let p_from: String
    let p_to: String
}

nonisolated private struct SessionParams: Encodable, Sendable {
    let p_session_id: String
}

nonisolated private struct LocationParams: Encodable, Sendable {
    let p_location_id: String
}

nonisolated private struct OrganizationParams: Encodable, Sendable {
    let p_organization_id: String
}

nonisolated private struct BookParams: Encodable, Sendable {
    let p_session_id: String
    let p_station_id: String

    enum CodingKeys: String, CodingKey { case p_session_id, p_station_id, p_profile_id }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(p_session_id, forKey: .p_session_id)
        try c.encode(p_station_id, forKey: .p_station_id)
        try c.encodeNil(forKey: .p_profile_id)
    }
}

nonisolated private struct CancelParams: Encodable, Sendable {
    let p_booking_id: String
    let p_waive_penalty: Bool
}

nonisolated private struct ChangeParams: Encodable, Sendable {
    let p_booking_id: String
    let p_station_id: String
}

nonisolated private struct WaitlistParams: Encodable, Sendable {
    let p_session_id: String

    enum CodingKeys: String, CodingKey { case p_session_id, p_profile_id }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(p_session_id, forKey: .p_session_id)
        try c.encodeNil(forKey: .p_profile_id)
    }
}

nonisolated private struct LeaveWaitlistParams: Encodable, Sendable {
    let p_entry_id: String
}

nonisolated private struct NameParams: Encodable, Sendable {
    let p_first_name: String
    let p_last_name: String
    let p_email_marketing: Bool
    let p_sms_marketing: Bool
}

nonisolated private struct BirthdayParams: Encodable, Sendable {
    let p_birthday: String
}

nonisolated private struct PhotoParams: Encodable, Sendable {
    let p_path: String
}
