"""Generate GymF1re.xcodeproj using only the Python standard library."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
project_dir = root / "GymF1re.xcodeproj"
objects = {}


def oid(name: str) -> str:
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()


def ref(name: str) -> str:
    return "@" + oid(name)


def obj(key: str, isa: str, **fields) -> str:
    objects[oid(key)] = dict(isa=isa, **fields)
    return ref(key)


def serialize(value) -> str:
    if isinstance(value, dict):
        return "{ " + " ".join(f"{serialize(k)} = {serialize(v)};" for k, v in value.items()) + " }"
    if isinstance(value, list):
        return "( " + "".join(serialize(v) + ", " for v in value) + ")"
    if isinstance(value, int):
        return str(value)
    return value[1:] if value.startswith("@") else json.dumps(value, ensure_ascii=False)


def configs(name: str, common: dict) -> str:
    refs = []
    for config in ("Debug", "Release"):
        settings = dict(common)
        settings.update(SWIFT_OPTIMIZATION_LEVEL="-Onone" if config == "Debug" else "-O")
        if config == "Debug":
            settings.update(SWIFT_ACTIVE_COMPILATION_CONDITIONS="DEBUG")
        refs.append(obj(name + config, "XCBuildConfiguration", name=config, buildSettings=settings))
    return obj(
        name + "configs",
        "XCConfigurationList",
        buildConfigurations=refs,
        defaultConfigurationIsVisible=0,
        defaultConfigurationName="Release",
    )


def files(paths: list[str]):
    file_refs, build_refs = [], []
    kind_map = {
        ".swift": "sourcecode.swift",
        ".xcassets": "folder.assetcatalog",
        ".json": "text.json",
        ".mp4": "video.mpeg-4",
        ".jpg": "image.jpeg",
    }
    for path in paths:
        kind = kind_map[Path(path).suffix]
        file_ref = obj(path, "PBXFileReference", lastKnownFileType=kind, path=path, sourceTree="SOURCE_ROOT")
        file_refs.append(file_ref)
        build_refs.append(obj(path + "build", "PBXBuildFile", fileRef=file_ref))
    return file_refs, build_refs


def relative_glob(pattern: str) -> list[str]:
    return sorted(p.relative_to(root).as_posix() for p in root.glob(pattern))


def target(name: str, source_paths: list[str], resource_paths: list[str], is_test: bool = False):
    file_refs, sources = files(source_paths)
    resource_refs, bundle = files(resource_paths)
    product = name + (".xctest" if is_test else ".app")
    product_ref = obj(
        product,
        "PBXFileReference",
        explicitFileType="wrapper.cfbundle" if is_test else "wrapper.application",
        includeInIndex=0,
        path=product,
        sourceTree="BUILT_PRODUCTS_DIR",
    )
    base = dict(
        PRODUCT_NAME="$(TARGET_NAME)",
        PRODUCT_BUNDLE_IDENTIFIER="com.gymf1re.app" + (".uitests" if is_test else ""),
        GENERATE_INFOPLIST_FILE="YES",
        CURRENT_PROJECT_VERSION=1,
        MARKETING_VERSION="1.0.0",
    )
    deps = []
    if is_test:
        base.update(TEST_TARGET_NAME="GymF1re")
        proxy = obj(
            "proxy",
            "PBXContainerItemProxy",
            containerPortal=ref("project"),
            proxyType=1,
            remoteGlobalIDString=ref("GymF1re"),
            remoteInfo="GymF1re",
        )
        deps.append(obj("dependency", "PBXTargetDependency", target=ref("GymF1re"), targetProxy=proxy))
    else:
        base.update(
            INFOPLIST_KEY_CFBundleDisplayName="GymF1re",
            INFOPLIST_KEY_UILaunchScreen_Generation="YES",
            INFOPLIST_KEY_LSApplicationCategoryType="public.app-category.healthcare-fitness",
            ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon",
            ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME="AccentColor",
            TARGETED_DEVICE_FAMILY=1,
            INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES",
            INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents="YES",
            INFOPLIST_KEY_UISupportedInterfaceOrientations="UIInterfaceOrientationPortrait",
        )
    phases = [
        obj(
            name + phase,
            "PBX" + phase + "BuildPhase",
            buildActionMask=2147483647,
            files=members,
            runOnlyForDeploymentPostprocessing=0,
        )
        for phase, members in [("Sources", sources), ("Frameworks", []), ("Resources", bundle)]
    ]
    target_ref = obj(
        name,
        "PBXNativeTarget",
        buildConfigurationList=configs(name, base),
        buildPhases=phases,
        buildRules=[],
        dependencies=deps,
        name=name,
        productName=name,
        productReference=product_ref,
        productType="com.apple.product-type.bundle.ui-testing" if is_test else "com.apple.product-type.application",
    )
    return target_ref, file_refs + resource_refs, product_ref


resources = (
    ["Resources/Assets.xcassets"]
    + relative_glob("Resources/Media/*.json")
    + relative_glob("Resources/Media/*.mp4")
    + relative_glob("Resources/Media/*.jpg")
)
app, app_files, app_product = target(
    "GymF1re",
    relative_glob("Sources/App/*.swift") + relative_glob("Sources/Core/*.swift"),
    resources,
)
tests, test_files, test_product = target("GymF1reUITests", relative_glob("UITests/*.swift"), [], True)
products = obj("products", "PBXGroup", children=[app_product, test_product], name="Products", sourceTree="<group>")
main = obj("main", "PBXGroup", children=app_files + test_files + [products], sourceTree="<group>")
project = obj(
    "project",
    "PBXProject",
    attributes={
        "LastUpgradeCheck": "2600",
        "TargetAttributes": {oid("GymF1reUITests"): {"TestTargetID": ref("GymF1re")}},
    },
    buildConfigurationList=configs(
        "project",
        dict(
            IPHONEOS_DEPLOYMENT_TARGET="18.0",
            SDKROOT="iphoneos",
            SWIFT_VERSION="5.0",
            ENABLE_USER_SCRIPT_SANDBOXING="YES",
        ),
    ),
    compatibilityVersion="Xcode 14.0",
    developmentRegion="zh-Hans",
    hasScannedForEncodings=0,
    knownRegions=["zh-Hans", "en", "Base"],
    mainGroup=main,
    productRefGroup=products,
    projectDirPath="",
    projectRoot="",
    targets=[app, tests],
)

project_dir.mkdir(exist_ok=True)
body = ["// !$*UTF8*$!", "{", "  archiveVersion = 1;", "  classes = {};", "  objectVersion = 56;", "  objects = {"]
body.extend(f"    {key} = {serialize(fields)};" for key, fields in objects.items())
body.extend(["  };", f"  rootObject = {serialize(project)};", "}", ""])
(project_dir / "project.pbxproj").write_text("\n".join(body), encoding="utf-8")

schemes = project_dir / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)


def build_ref(name: str, product: str) -> str:
    return (
        f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{oid(name)}" '
        f'BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:GymF1re.xcodeproj"/>'
    )


app_ref = build_ref("GymF1re", "GymF1re.app")
test_ref = build_ref("GymF1reUITests", "GymF1reUITests.xctest")
(schemes / "GymF1re.xcscheme").write_text(
    f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{app_ref}</BuildActionEntry>
    <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{test_ref}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{test_ref}</TestableReference></Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release"><BuildableProductRunnable runnableDebuggingMode="0">{app_ref}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
""",
    encoding="utf-8",
)
print(f"Generated GymF1re.xcodeproj with {len(app_files)} app entries and {len(test_files)} UI test entries.")
