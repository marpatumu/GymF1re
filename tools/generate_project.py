"""Generate GymF1re.xcodeproj (App + Live Activity WidgetExtension + UITests) using stdlib only."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
project_dir = root / "GymF1re.xcodeproj"
objects = {}
file_ref_cache: dict[str, str] = {}

APP_VERSION = "1.6.6"
APP_NAME = "训记FIRE"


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


def ensure_file_ref(path: str) -> str:
    if path in file_ref_cache:
        return file_ref_cache[path]
    kind_map = {
        ".swift": "sourcecode.swift",
        ".xcassets": "folder.assetcatalog",
        ".storyboard": "file.storyboard",
        ".json": "text.json",
        ".mp4": "video.mpeg-4",
        ".jpg": "image.jpeg",
        ".png": "image.png",
        ".woff": "file",
        ".plist": "text.plist.xml",
    }
    kind = kind_map[Path(path).suffix]
    fref = obj(path, "PBXFileReference", lastKnownFileType=kind, path=path, sourceTree="SOURCE_ROOT")
    file_ref_cache[path] = fref
    return fref


def files(target_name: str, paths: list[str]):
    build_refs = []
    for path in paths:
        file_ref = ensure_file_ref(path)
        build_refs.append(obj(f"{target_name}:{path}:build", "PBXBuildFile", fileRef=file_ref))
    return build_refs


def relative_glob(pattern: str) -> list[str]:
    return sorted(p.relative_to(root).as_posix() for p in root.glob(pattern))


def make_dependency(dep_key: str, target_name: str) -> str:
    proxy = obj(
        dep_key + ":proxy",
        "PBXContainerItemProxy",
        containerPortal=ref("project"),
        proxyType=1,
        remoteGlobalIDString=ref(target_name),
        remoteInfo=target_name,
    )
    return obj(dep_key, "PBXTargetDependency", target=ref(target_name), targetProxy=proxy)


def target(
    name: str,
    source_paths: list[str],
    resource_paths: list[str],
    kind: str,  # "app" | "widget" | "uitest"
    extra_phases: list[str] | None = None,
    deps: list[str] | None = None,
):
    sources = files(name, source_paths)
    bundle = files(name, resource_paths)

    if kind == "uitest":
        product = name + ".xctest"
        explicit_type = "wrapper.cfbundle"
        product_type = "com.apple.product-type.bundle.ui-testing"
        bundle_id = "com.gymf1re.app.uitests"
    elif kind == "widget":
        product = name + ".appex"
        explicit_type = "wrapper.app-extension"
        product_type = "com.apple.product-type.app-extension"
        bundle_id = "com.gymf1re.app.widgets"
    else:
        product = name + ".app"
        explicit_type = "wrapper.application"
        product_type = "com.apple.product-type.application"
        bundle_id = "com.gymf1re.app"

    product_ref = obj(
        product,
        "PBXFileReference",
        explicitFileType=explicit_type,
        includeInIndex=0,
        path=product,
        sourceTree="BUILT_PRODUCTS_DIR",
    )

    base = dict(
        PRODUCT_NAME="$(TARGET_NAME)",
        PRODUCT_BUNDLE_IDENTIFIER=bundle_id,
        GENERATE_INFOPLIST_FILE="YES",
        CURRENT_PROJECT_VERSION=1,
        MARKETING_VERSION=APP_VERSION,
        TARGETED_DEVICE_FAMILY=1,
    )

    if kind == "uitest":
        base.update(TEST_TARGET_NAME="GymF1re")
    elif kind == "widget":
        ensure_file_ref("Widgets/Info.plist")
        base.update(
            INFOPLIST_FILE="Widgets/Info.plist",
            INFOPLIST_KEY_CFBundleDisplayName=f"{APP_NAME} 灵动岛",
            APPLICATION_EXTENSION_API_ONLY="YES",
            SKIP_INSTALL="YES",
            LD_RUNPATH_SEARCH_PATHS=[
                "$(inherited)",
                "@executable_path/Frameworks",
                "@executable_path/../../Frameworks",
            ],
        )
    else:
        ensure_file_ref("Resources/Info.plist")
        base.update(
            INFOPLIST_FILE="Resources/Info.plist",
            INFOPLIST_KEY_CFBundleDisplayName=APP_NAME,
            INFOPLIST_KEY_LSApplicationCategoryType="public.app-category.healthcare-fitness",
            ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon",
            ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME="AccentColor",
            INFOPLIST_KEY_UIApplicationSceneManifest_Generation="YES",
            INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents="YES",
            INFOPLIST_KEY_UISupportedInterfaceOrientations="UIInterfaceOrientationPortrait",
            COMPRESS_PNG_FILES="NO",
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
    if extra_phases:
        phases.extend(extra_phases)

    target_ref = obj(
        name,
        "PBXNativeTarget",
        buildConfigurationList=configs(name, base),
        buildPhases=phases,
        buildRules=[],
        dependencies=deps or [],
        name=name,
        productName=name,
        productReference=product_ref,
        productType=product_type,
    )
    return target_ref, product_ref


shared_sources = relative_glob("Sources/Shared/*.swift")
widget_sources = relative_glob("Widgets/*.swift") + shared_sources + ["Sources/Core/AppBrand.swift"]
app_sources = relative_glob("Sources/App/*.swift") + relative_glob("Sources/Core/*.swift") + shared_sources
uitest_sources = relative_glob("UITests/*.swift")

resources = (
    ["Resources/Assets.xcassets", "Resources/LaunchScreen.storyboard"]
    + ["Sources/Core/Resources/ExerciseCatalog.json"]
    + ["Resources/Media/MediaManifest.json"]
    + relative_glob("Resources/Media/Posters/*.jpg")
    + relative_glob("Resources/Share/Art/*.png")
    + relative_glob("Resources/Share/Fonts/*.woff")
    + relative_glob("Resources/Rest/*.png")
)

# 1. Widget Extension target (Live Activity / Dynamic Island)
widget_target, widget_product = target("GymF1reWidgets", widget_sources, [], "widget")

# 2. Embed Foundation Extensions phase for main App target
embed_widget_build = obj(
    "GymF1reWidgets:embed",
    "PBXBuildFile",
    fileRef=widget_product,
    settings={"ATTRIBUTES": ["RemoveHeadersOnCopy"]},
)
embed_extensions_phase = obj(
    "GymF1reEmbedExtensions",
    "PBXCopyFilesBuildPhase",
    buildActionMask=2147483647,
    dstPath="",
    dstSubfolderSpec=13,
    files=[embed_widget_build],
    name="Embed Foundation Extensions",
    runOnlyForDeploymentPostprocessing=0,
)
app_dep_widget = make_dependency("GymF1re->GymF1reWidgets", "GymF1reWidgets")

# 3. Main App target
app_target, app_product = target(
    "GymF1re",
    app_sources,
    resources,
    "app",
    extra_phases=[embed_extensions_phase],
    deps=[app_dep_widget],
)

# 4. UI Tests target
uitest_dep_app = make_dependency("GymF1reUITests->GymF1re", "GymF1re")
tests_target, test_product = target(
    "GymF1reUITests",
    uitest_sources,
    [],
    "uitest",
    deps=[uitest_dep_app],
)

products = obj(
    "products",
    "PBXGroup",
    children=[app_product, widget_product, test_product],
    name="Products",
    sourceTree="<group>",
)
main_children = list(file_ref_cache.values()) + [products]
main = obj("main", "PBXGroup", children=main_children, sourceTree="<group>")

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
    targets=[app_target, widget_target, tests_target],
)

project_dir.mkdir(exist_ok=True)
body = ["// !$*UTF8*$!", "{", "  archiveVersion = 1;", "  classes = {};", "  objectVersion = 56;", "  objects = {"]
body.extend(f"    {key} = {serialize(fields)};" for key, fields in objects.items())
body.extend(["  };", f"  rootObject = {serialize(project)};", "}", ""])
(project_dir / "project.pbxproj").write_text("\n".join(body), encoding="utf-8", newline="\n")

schemes = project_dir / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)


def build_ref(name: str, product: str) -> str:
    return (
        f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{oid(name)}" '
        f'BuildableName="{product}" BlueprintName="{name}" ReferencedContainer="container:GymF1re.xcodeproj"/>'
    )


app_ref = build_ref("GymF1re", "GymF1re.app")
widget_ref = build_ref("GymF1reWidgets", "GymF1reWidgets.appex")
test_ref = build_ref("GymF1reUITests", "GymF1reUITests.xctest")
(schemes / "GymF1re.xcscheme").write_text(
    f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{widget_ref}</BuildActionEntry>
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
    newline="\n",
)
print(
    f"Generated GymF1re.xcodeproj v{APP_VERSION}: {len(app_sources)} app sources, "
    f"{len(widget_sources)} widget sources, {len(uitest_sources)} UI test sources, {len(resources)} resources."
)
