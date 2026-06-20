enum PDFiumBootstrap {
    static func ensureInitialized() {
        _ = VMSPDFiumBridge.versionString()
    }

    static func pageCount(for url: URL, password: String?) throws -> Int {
        ensureInitialized()
        return try VMSPDFiumBridge.pageCountForDocument(atPath: url.path, password: password).intValue
    }
}
