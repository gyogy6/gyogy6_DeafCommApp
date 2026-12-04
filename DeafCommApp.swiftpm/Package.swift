// swift-tools-version: 5.9

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "DeafCommApp",
    platforms: [
        .iOS("18.0")
    ],
    products: [
        .iOSApplication(
            name: "DeafCommApp",
            targets: ["AppModule"],
            bundleIdentifier: "com.gyogy6.deafcommapp",
            displayVersion: "0.1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .chatMessage),
            accentColor: .presetColor(.blue),
            supportedDeviceFamilies: [
                .pad
            ],
            supportedInterfaceOrientations: [
                .landscapeRight,
                .landscapeLeft,
                .portrait,
                .portraitUpsideDown
            ],
            capabilities: [
                .microphone(purposeString: "お世話をする人の声を文字にするために使います"),
                .speechRecognition(purposeString: "話した内容をこのiPadの中で文字にするために使います")
            ]
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
