public enum ToolboxURL {
    // Keep the configured path prefix and normalize only the join boundary.
    public static func join(_ baseURL: String, _ path: String) -> String {
        var base = baseURL
        while base.last == "/" {
            base.removeLast()
        }
        return base + "/" + path.drop(while: { $0 == "/" })
    }
}
