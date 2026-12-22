import AppKit
import UniformTypeIdentifiers

let app = URL(fileURLWithPath: CommandLine.arguments[1])
let type = UTType(filenameExtension: "md")!
guard Bundle(url: app)?.bundleIdentifier == "in.paulbout.Folio", type.identifier == "net.daringfireball.markdown" else {
    fatalError("Check the app and file type before registering.")
}
let workspace = NSWorkspace.shared
print("Previous handler", workspace.urlForApplication(toOpen: type)?.path ?? "none")
workspace.setDefaultApplication(at: app, toOpen: type) { error in
    if let error { print(error.localizedDescription) }
    let new = workspace.urlForApplication(toOpen: type)
    print("Current handler", new?.path ?? "none")
    exit(new?.standardizedFileURL == app.standardizedFileURL ? 0 : 1)
}
RunLoop.main.run()
