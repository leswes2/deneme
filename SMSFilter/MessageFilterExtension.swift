// SMSFilter/MessageFilterExtension.swift
import IdentityLookup

final class MessageFilterExtension: ILMessageFilterExtension {}

extension MessageFilterExtension: ILMessageFilterQueryHandling {
    func handle(_ queryRequest: ILMessageFilterQueryRequest,
                context: ILMessageFilterExtensionContext,
                completion: @escaping (ILMessageFilterQueryResponse) -> Void) {
        let response = ILMessageFilterQueryResponse()
        // TANI SÜRÜMÜ: App Group'a bakmadan rehberde olmayan herkesi Gereksiz'e atar.
        response.action = .junk
        completion(response)
    }
}
