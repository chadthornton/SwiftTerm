import Cocoa

struct HandlerRegistration {
    let metadata: HandlerMetadata
    let surfaceType: SurfaceType
    let capabilities: Set<Capability>
}

class HandlerRegistry {
    static let shared = HandlerRegistry()

    private var registrations: [String: HandlerRegistration] = [:]
    private var defaults: [SurfaceType: String] = [:]

    func register(_ registration: HandlerRegistration) {
        registrations[registration.metadata.id] = registration
        if defaults[registration.surfaceType] == nil {
            defaults[registration.surfaceType] = registration.metadata.id
        }
    }

    func setDefault(handlerId: String, for surfaceType: SurfaceType) {
        defaults[surfaceType] = handlerId
    }

    func defaultHandlerId(for surfaceType: SurfaceType) -> String? {
        defaults[surfaceType]
    }

    func registration(for handlerId: String) -> HandlerRegistration? {
        registrations[handlerId]
    }

    func allRegistrations(for surfaceType: SurfaceType) -> [HandlerRegistration] {
        registrations.values.filter { $0.surfaceType == surfaceType }
    }
}
