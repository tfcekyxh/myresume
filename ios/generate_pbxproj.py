#!/usr/bin/env python3
"""生成 MyResume.xcodeproj/project.pbxproj（iOS 16 目标）。

用脚本生成而非手写，是为了保证 24 位十六进制 ID 唯一、引用一致——
这类 ID 手写出错时 Xcode 会报「无法打开工程」，且本机无 Xcode 无法即时验证。
生成产物入库后，本脚本保留作为「增删文件后重新生成」的辅助工具。
"""
from pathlib import Path

ROOT = Path(__file__).parent / "MyResume" / "MyResume.xcodeproj"

# ---- 文件清单（相对 MyResume/ 源码目录）----
# (路径, 所属组, 构建阶段)  phase: sources / resources / none
FILES = [
    ("MyResumeApp.swift",                 "root",      "sources"),
    ("Models/ResumeModels.swift",         "Models",    "sources"),
    ("Models/APIModels.swift",            "Models",    "sources"),
    ("Networking/AppConfig.swift",        "Networking","sources"),
    ("Storage/LocalDatabase.swift",       "Storage",   "sources"),
    ("Storage/EmbeddedFont.swift",        "Storage",   "sources"),
    ("Storage/ZipWriter.swift",           "Storage",   "sources"),
    ("Storage/LocalDocxExporter.swift",   "Storage",   "sources"),
    ("Storage/LocalPdfExporter.swift",    "Storage",   "sources"),
    ("Storage/LocalResumeParser.swift",   "Storage",   "sources"),
    ("Services/APIServices.swift",        "Services",  "sources"),
    ("State/AppState.swift",              "State",     "sources"),
    ("State/DraftViewModel.swift",        "State",     "sources"),
    ("Utils/DateFormatting.swift",        "Utils",     "sources"),
    ("Utils/FontDetector.swift",          "Utils",     "sources"),
    ("Utils/CommonTypes.swift",           "Utils",     "sources"),
    ("Utils/iOSBridges.swift",            "Utils",     "sources"),
    ("Views/RootView.swift",              "Views",     "sources"),
    ("Views/SettingsView.swift",          "Views",     "sources"),
    ("Views/ResumeListView.swift",        "Views",     "sources"),
    ("Views/ResumeDetailView.swift",      "Views",     "sources"),
    ("Views/EditResumeView.swift",        "Views",     "sources"),
    ("Views/VersionsView.swift",          "Views",     "sources"),
    ("Views/ImportResumeView.swift",      "Views",     "sources"),
    ("Views/AdminBackupView.swift",       "Views",     "sources"),
    ("Views/CommonViews.swift",           "Views",     "sources"),
    ("Views/ResumeReadonlyView.swift",    "Views",     "sources"),
    ("Views/ResumeForm/ResumeFormView.swift","ResumeForm","sources"),
    ("Views/ResumeForm/PointsEditor.swift","ResumeForm","sources"),
    ("Views/ResumeForm/PhotoField.swift", "ResumeForm","sources"),
    ("Assets.xcassets",                   "root",      "resources"),
    ("Fonts/NotoSansSC-Regular.ttf", "Fonts", "resources"),
    ("Fonts/NotoSansSC-Bold.ttf",    "Fonts", "resources"),
    ("Info.plist",                        "root",      "none"),
]

# ---- ID 分配 ----
counter = 0
def nid():
    global counter
    counter += 1
    return f"{counter:024X}"

PROJECT_ID = nid()
MAIN_GROUP = nid()
PRODUCTS_GROUP = nid()
APP_PRODUCT = nid()
TARGET_ID = nid()
SOURCES_PHASE = nid()
FRAMEWORKS_PHASE = nid()
RESOURCES_PHASE = nid()
PROJECT_LIST = nid()
TARGET_LIST = nid()
PROJ_DEBUG = nid()
PROJ_RELEASE = nid()
TGT_DEBUG = nid()
TGT_RELEASE = nid()

# --- UI 测试 target ---
TEST_PRODUCT = nid()
TEST_TARGET_ID = nid()
TEST_SOURCES_PHASE = nid()
TEST_FRAMEWORKS_PHASE = nid()
TEST_PRODUCT_REF = nid()          # XCTest.framework 的 file ref
TEST_FILE_REF = nid()             # 测试 swift 的 file ref
TEST_BUILD_FILE = nid()           # 测试 swift 的 build file
TEST_FRAMEWORK_BUILD_FILE = nid() # XCTest.framework 的 build file
TEST_GROUP = nid()
TEST_LIST = nid()
TEST_DEBUG = nid()
TEST_RELEASE = nid()
TEST_DEPENDENCY = nid()
TEST_TARGET_DEP_PROXY = nid()

TEST_FILES = [
    ("MyResumeUITests.swift", "MyResumeUITests"),
]

GROUP_IDS = {
    "root": MAIN_GROUP,
    "Models": nid(),
    "Networking": nid(),
    "Services": nid(),
    "Storage": nid(),
    "Fonts": nid(),
    "State": nid(),
    "Utils": nid(),
    "Views": nid(),
    "ResumeForm": nid(),
}
GROUP_NAMES = {
    "Models": "Models",
    "Networking": "Networking",
    "Services": "Services",
    "Storage": "Storage",
    "Fonts": "Fonts",
    "State": "State",
    "Utils": "Utils",
    "Views": "Views",
    "ResumeForm": "ResumeForm",
}

# 每个文件一个 fileRef；source/resource 文件另有 buildFile
file_refs = {}
build_files = {}
for path, group, phase in FILES:
    file_refs[path] = nid()
    if phase in ("sources", "resources"):
        build_files[path] = nid()

def fref_comment(path):
    return path.split("/")[-1]

# ---- 生成 ----
L = []
def add(line=""):
    L.append(line)

add("// !$*UTF8*$!")
add("{")
add("\tarchiveVersion = 1;")
add("\tclasses = {")
add("\t};")
add("\tobjectVersion = 56;")
add("\tobjects = {")

# PBXBuildFile
add("\n/* Begin PBXBuildFile section */")
for path, group, phase in FILES:
    if path in build_files:
        name = fref_comment(path)
        if path.endswith(".swift"):
            add(f"\t\t{build_files[path]} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_refs[path]} /* {name} */; }};")
        else:
            add(f"\t\t{build_files[path]} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {file_refs[path]} /* {name} */; }};")
# UI 测试：测试源文件 + XCTest.framework
for name, _ in TEST_FILES:
    add(f"\t\t{TEST_BUILD_FILE} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {TEST_FILE_REF} /* {name} */; }};")
add(f"\t\t{TEST_FRAMEWORK_BUILD_FILE} /* XCTest.framework in Frameworks */ = {{isa = PBXBuildFile; fileRef = {TEST_PRODUCT_REF} /* XCTest.framework */; }};")
add("/* End PBXBuildFile section */")

# PBXFileReference
add("\n/* Begin PBXFileReference section */")
add(f"\t\t{APP_PRODUCT} /* MyResume.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = MyResume.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
for path, group, phase in FILES:
    ref = file_refs[path]
    name = fref_comment(path)
    if path.endswith(".swift"):
        add(f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = \"<group>\"; }};")
    elif path.endswith(".xcassets"):
        add(f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = {name}; sourceTree = \"<group>\"; }};")
    elif path.endswith(".plist"):
        add(f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = {name}; sourceTree = \"<group>\"; }};")
    elif path.endswith(".ttf"):
        add(f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = file; path = {name}; sourceTree = \"<group>\"; }};")
# UI 测试产品 + 文件引用
add(f"\t\t{TEST_PRODUCT} /* MyResumeUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = MyResumeUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};")
for name, _ in TEST_FILES:
    add(f"\t\t{TEST_FILE_REF} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = \"<group>\"; }};")
add(f"\t\t{TEST_PRODUCT_REF} /* XCTest.framework */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = XCTest.framework; path = System/Library/Frameworks/XCTest.framework; sourceTree = SDKROOT; }};")
add("/* End PBXFileReference section */")

# PBXFrameworksBuildPhase
add("\n/* Begin PBXFrameworksBuildPhase section */")
add(f"\t\t{FRAMEWORKS_PHASE} /* Frameworks */ = {{")
add("\t\t\tisa = PBXFrameworksBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXFrameworksBuildPhase section */")

# PBXGroup
add("\n/* Begin PBXGroup section */")
# main group children: sub groups + files at root + products
children = []
for key in ["Models", "Networking", "Services", "State", "Utils", "Storage", "Fonts", "Views"]:
    children.append(f"{GROUP_IDS[key]} /* {key} */")
children.append(f"{PRODUCTS_GROUP} /* Products */")
# 测试源码在 ios/MyResume/MyResumeUITests/，相对主 group 的 path=MyResume 要往上一级
children.append(f"{TEST_GROUP} /* MyResumeUITests */")
for path, group, phase in FILES:
    if group == "root" and path != "Info.plist":
        children.append(f"{file_refs[path]} /* {fref_comment(path)} */")
add(f"\t\t{MAIN_GROUP} = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for c in children:
    add(f"\t\t\t\t{c},")
add("\t\t\t);")
# 源码实际位于 ios/MyResume/MyResume/ 子目录；主 group 需指向它，
# 否则 Xcode 会在工程目录 ios/MyResume/ 下找 swift 文件而全部找不到。
add("\t\t\tpath = MyResume;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

# sub groups
for key in ["Models", "Networking", "Services", "State", "Utils", "Storage", "Fonts", "Views"]:
    if key == "Views":
        kids = [f"{GROUP_IDS['ResumeForm']} /* ResumeForm */"]
    else:
        kids = []
    for path, group, phase in FILES:
        if group == key:
            kids.append(f"{file_refs[path]} /* {fref_comment(path)} */")
    add(f"\t\t{GROUP_IDS[key]} /* {key} */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    for k in kids:
        add(f"\t\t\t\t{k},")
    add("\t\t\t);")
    add(f"\t\t\tpath = {key};")
    add("\t\t\tsourceTree = \"<group>\";")
    add("\t\t};")

# ResumeForm group
rf_kids = [f"{file_refs[path]} /* {fref_comment(path)} */" for path, g, p in FILES if g == "ResumeForm"]
add(f"\t\t{GROUP_IDS['ResumeForm']} /* ResumeForm */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for k in rf_kids:
    add(f"\t\t\t\t{k},")
add("\t\t\t);")
add("\t\t\tpath = ResumeForm;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

# UI 测试 group
add(f"\t\t{TEST_GROUP} /* MyResumeUITests */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
for name, _ in TEST_FILES:
    add(f"\t\t\t\t{TEST_FILE_REF} /* {name} */,")
add("\t\t\t);")
add("\t\t\tpath = ../MyResumeUITests;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")

add(f"\t\t{PRODUCTS_GROUP} /* Products */ = {{")
add("\t\t\tisa = PBXGroup;")
add("\t\t\tchildren = (")
add(f"\t\t\t\t{APP_PRODUCT} /* MyResume.app */,")
add(f"\t\t\t\t{TEST_PRODUCT} /* MyResumeUITests.xctest */,")
add("\t\t\t);")
add("\t\t\tname = Products;")
add("\t\t\tsourceTree = \"<group>\";")
add("\t\t};")
add("/* End PBXGroup section */")

# PBXNativeTarget
add("\n/* Begin PBXNativeTarget section */")
add(f"\t\t{TARGET_ID} /* MyResume */ = {{")
add("\t\t\tisa = PBXNativeTarget;")
add(f"\t\t\tbuildConfigurationList = {TARGET_LIST} /* Build configuration list for PBXNativeTarget \"MyResume\" */;")
add("\t\t\tbuildPhases = (")
add(f"\t\t\t\t{SOURCES_PHASE} /* Sources */,")
add(f"\t\t\t\t{FRAMEWORKS_PHASE} /* Frameworks */,")
add(f"\t\t\t\t{RESOURCES_PHASE} /* Resources */,")
add("\t\t\t);")
add("\t\t\tbuildRules = (")
add("\t\t\t);")
add("\t\t\tdependencies = (")
add("\t\t\t);")
add("\t\t\tname = MyResume;")
add("\t\t\tproductName = MyResume;")
add(f"\t\t\tproductReference = {APP_PRODUCT} /* MyResume.app */;")
add("\t\t\tproductType = \"com.apple.product-type.application\";")
add("\t\t};")

# UI 测试 target
add(f"\t\t{TEST_TARGET_ID} /* MyResumeUITests */ = {{")
add("\t\t\tisa = PBXNativeTarget;")
add(f"\t\t\tbuildConfigurationList = {TEST_LIST} /* Build configuration list for PBXNativeTarget \"MyResumeUITests\" */;")
add("\t\t\tbuildPhases = (")
add(f"\t\t\t\t{TEST_SOURCES_PHASE} /* Sources */,")
add(f"\t\t\t\t{TEST_FRAMEWORKS_PHASE} /* Frameworks */,")
add("\t\t\t);")
add("\t\t\tbuildRules = (")
add("\t\t\t);")
add("\t\t\tdependencies = (")
add(f"\t\t\t\t{TEST_DEPENDENCY} /* PBXTargetDependency */,")
add("\t\t\t);")
add("\t\t\tname = MyResumeUITests;")
add("\t\t\tproductName = MyResumeUITests;")
add(f"\t\t\tproductReference = {TEST_PRODUCT} /* MyResumeUITests.xctest */;")
add("\t\t\tproductType = \"com.apple.product-type.bundle.ui-testing\";")
add("\t\t};")
add("/* End PBXNativeTarget section */")

# PBXTargetDependency（测试 target 依赖主 target）
add("\n/* Begin PBXTargetDependency section */")
add(f"\t\t{TEST_DEPENDENCY} /* PBXTargetDependency */ = {{")
add("\t\t\tisa = PBXTargetDependency;")
add(f"\t\t\ttarget = {TARGET_ID} /* MyResume */;")
add(f"\t\t\ttargetProxy = {TEST_TARGET_DEP_PROXY} /* PBXContainerItemProxy */;")
add("\t\t};")
add("/* End PBXTargetDependency section */")

# PBXContainerItemProxy
add("\n/* Begin PBXContainerItemProxy section */")
add(f"\t\t{TEST_TARGET_DEP_PROXY} /* PBXContainerItemProxy */ = {{")
add("\t\t\tisa = PBXContainerItemProxy;")
add(f"\t\t\tcontainerPortal = {PROJECT_ID} /* Project object */;")
add("\t\t\tproxyType = 1;")
add(f"\t\t\tremoteGlobalIDString = {TARGET_ID};")
add("\t\t\tremoteInfo = MyResume;")
add("\t\t};")
add("/* End PBXContainerItemProxy section */")

# PBXProject
add("\n/* Begin PBXProject section */")
add(f"\t\t{PROJECT_ID} /* Project object */ = {{")
add("\t\t\tisa = PBXProject;")
add("\t\t\tattributes = {")
add("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
add("\t\t\t\tLastSwiftUpdateCheck = 1500;")
add("\t\t\t\tLastUpgradeCheck = 1600;")
add("\t\t\t\tTargetAttributes = {")
add(f"\t\t\t\t\t{TARGET_ID} = {{")
add("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
add("\t\t\t\t\t};")
add(f"\t\t\t\t\t{TEST_TARGET_ID} = {{")
add("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
add("\t\t\t\t\t\tTestTargetID = " + TARGET_ID + ";")
add("\t\t\t\t\t};")
add("\t\t\t\t};")
add("\t\t\t};")
add(f"\t\t\tbuildConfigurationList = {PROJECT_LIST} /* Build configuration list for PBXProject \"MyResume\" */;")
add("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
add("\t\t\tdevelopmentRegion = en;")
add("\t\t\thasScannedForEncodings = 0;")
add("\t\t\tknownRegions = (")
add("\t\t\t\ten,")
add("\t\t\t\tBase,")
add("\t\t\t);")
add(f"\t\t\tmainGroup = {MAIN_GROUP};")
add(f"\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;")
add("\t\t\tprojectDirPath = \"\";")
add("\t\t\tprojectRoot = \"\";")
add("\t\t\ttargets = (")
add(f"\t\t\t\t{TARGET_ID} /* MyResume */,")
add(f"\t\t\t\t{TEST_TARGET_ID} /* MyResumeUITests */,")
add("\t\t\t);")
add("\t\t};")
add("/* End PBXProject section */")

# PBXResourcesBuildPhase
add("\n/* Begin PBXResourcesBuildPhase section */")
add(f"\t\t{RESOURCES_PHASE} /* Resources */ = {{")
add("\t\t\tisa = PBXResourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for path, group, phase in FILES:
    if phase == "resources":
        add(f"\t\t\t\t{build_files[path]} /* {fref_comment(path)} in Resources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXResourcesBuildPhase section */")

# PBXSourcesBuildPhase
add("\n/* Begin PBXSourcesBuildPhase section */")
add(f"\t\t{SOURCES_PHASE} /* Sources */ = {{")
add("\t\t\tisa = PBXSourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for path, group, phase in FILES:
    if phase == "sources":
        add(f"\t\t\t\t{build_files[path]} /* {fref_comment(path)} in Sources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXSourcesBuildPhase section */")

# 测试 target 的 Sources phase
add("\n/* Begin PBXSourcesBuildPhase section (UITest) */")
add(f"\t\t{TEST_SOURCES_PHASE} /* Sources */ = {{")
add("\t\t\tisa = PBXSourcesBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
for name, _ in TEST_FILES:
    add(f"\t\t\t\t{TEST_BUILD_FILE} /* {name} in Sources */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXSourcesBuildPhase section (UITest) */")

# 测试 target 的 Frameworks phase
add("\n/* Begin PBXFrameworksBuildPhase section (UITest) */")
add(f"\t\t{TEST_FRAMEWORKS_PHASE} /* Frameworks */ = {{")
add("\t\t\tisa = PBXFrameworksBuildPhase;")
add("\t\t\tbuildActionMask = 2147483647;")
add("\t\t\tfiles = (")
add(f"\t\t\t\t{TEST_FRAMEWORK_BUILD_FILE} /* XCTest.framework in Frameworks */,")
add("\t\t\t);")
add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
add("\t\t};")
add("/* End PBXFrameworksBuildPhase section (UITest) */")

# XCBuildConfiguration - project
common_proj = [
    ("ALWAYS_SEARCH_USER_PATHS", "NO"),
    ("CLANG_ANALYZER_NONNULL", "YES"),
    ("CLANG_ENABLE_MODULES", "YES"),
    ("CLANG_ENABLE_OBJC_ARC", "YES"),
    ("CLANG_WARN_DOCUMENTATION_COMMENTS", "YES"),
    ("CLANG_WARN_UNGUARDED_AVAILABILITY", "YES_AGGRESSIVE"),
    ("COPY_PHASE_STRIP", "NO"),
    ("DEBUG_INFORMATION_FORMAT", "dwarf"),
    ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
    ("ENABLE_TESTABILITY", "YES"),
    ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
    ("GCC_DYNAMIC_NO_PIC", "NO"),
    ("GCC_NO_COMMON_BLOCKS", "YES"),
    ("GCC_OPTIMIZATION_LEVEL", "0"),
    ("GCC_PREPROCESSOR_DEFINITIONS", '("DEBUG=1", "$(inherited)")'),
    ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
    ("MTL_ENABLE_DEBUG_INFO", "INCLUDE_SOURCE"),
    ("MTL_FAST_MATH", "YES"),
    ("ONLY_ACTIVE_ARCH", "YES"),
    ("SDKROOT", "iphoneos"),
    ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "DEBUG"),
    ("SWIFT_OPTIMIZATION_LEVEL", "-Onone"),
]
release_proj = [
    ("ALWAYS_SEARCH_USER_PATHS", "NO"),
    ("CLANG_ENABLE_MODULES", "YES"),
    ("CLANG_ENABLE_OBJC_ARC", "YES"),
    ("COPY_PHASE_STRIP", "NO"),
    ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"'),
    ("ENABLE_NS_ASSERTIONS", "NO"),
    ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
    ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
    ("GCC_NO_COMMON_BLOCKS", "YES"),
    ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
    ("MTL_ENABLE_DEBUG_INFO", "NO"),
    ("MTL_FAST_MATH", "YES"),
    ("SDKROOT", "iphoneos"),
    ("SWIFT_COMPILATION_MODE", "wholemodule"),
    ("SWIFT_OPTIMIZATION_LEVEL", "-O"),
    ("VALIDATE_PRODUCT", "YES"),
]

def emit_config(cfg_id, name, settings):
    add(f"\t\t{cfg_id} /* {name} */ = {{")
    add("\t\t\tisa = XCBuildConfiguration;")
    add("\t\t\tbuildSettings = {")
    for k, v in settings:
        add(f"\t\t\t\t{k} = {v};")
    add("\t\t\t};")
    add(f"\t\t\tname = {name};")
    add("\t\t};")

add("\n/* Begin XCBuildConfiguration section */")
emit_config(PROJ_DEBUG, "Debug", common_proj)
emit_config(PROJ_RELEASE, "Release", release_proj)

# target configs
common_tgt = [
    ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
    ("ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME", "AccentColor"),
    ("CODE_SIGN_STYLE", "Automatic"),
    ("CURRENT_PROJECT_VERSION", "2"),
    ("GENERATE_INFOPLIST_FILE", "NO"),
    ("INFOPLIST_FILE", "MyResume/Info.plist"),
    ("INFOPLIST_KEY_UIApplicationSceneManifest_Generation", "YES"),
    ("LD_RUNPATH_SEARCH_PATHS", '("$(inherited)", "@executable_path/Frameworks")'),
    ("MARKETING_VERSION", "2.0"),
    ("OTHER_LDFLAGS", '("$(inherited)", "-lsqlite3")'),
    ("PRODUCT_BUNDLE_IDENTIFIER", "com.myresume.app"),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SWIFT_EMIT_LOC_STRINGS", "YES"),
    ("SWIFT_VERSION", "5.0"),
    ("TARGETED_DEVICE_FAMILY", '"1,2"'),
]
debug_tgt = common_tgt
release_tgt = common_tgt
emit_config(TGT_DEBUG, "Debug", debug_tgt)
emit_config(TGT_RELEASE, "Release", release_tgt)

# 测试 target configs
test_tgt = [
    ("CODE_SIGN_STYLE", "Automatic"),
    ("CURRENT_PROJECT_VERSION", "2"),
    ("GENERATE_INFOPLIST_FILE", "YES"),
    ("IPHONEOS_DEPLOYMENT_TARGET", "16.0"),
    ("LD_RUNPATH_SEARCH_PATHS", '("$(inherited)", "@executable_path/Frameworks", "@loader_path/Frameworks")'),
    ("MARKETING_VERSION", "2.0"),
    ("PRODUCT_BUNDLE_IDENTIFIER", "com.myresume.app.MyResumeUITests"),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SWIFT_EMIT_LOC_STRINGS", "YES"),
    ("SWIFT_VERSION", "5.0"),
    ("TARGETED_DEVICE_FAMILY", '"1,2"'),
    ("TEST_TARGET_NAME", "MyResume"),
]
emit_config(TEST_DEBUG, "Debug", test_tgt)
emit_config(TEST_RELEASE, "Release", test_tgt)
add("/* End XCBuildConfiguration section */")

# XCConfigurationList
add("\n/* Begin XCConfigurationList section */")
add(f"\t\t{PROJECT_LIST} /* Build configuration list for PBXProject \"MyResume\" */ = {{")
add("\t\t\tisa = XCConfigurationList;")
add("\t\t\tbuildConfigurations = (")
add(f"\t\t\t\t{PROJ_DEBUG} /* Debug */,")
add(f"\t\t\t\t{PROJ_RELEASE} /* Release */,")
add("\t\t\t);")
add("\t\t\tdefaultConfigurationIsVisible = 0;")
add("\t\t\tdefaultConfigurationName = Release;")
add("\t\t};")
add(f"\t\t{TARGET_LIST} /* Build configuration list for PBXNativeTarget \"MyResume\" */ = {{")
add("\t\t\tisa = XCConfigurationList;")
add("\t\t\tbuildConfigurations = (")
add(f"\t\t\t\t{TGT_DEBUG} /* Debug */,")
add(f"\t\t\t\t{TGT_RELEASE} /* Release */,")
add("\t\t\t);")
add("\t\t\tdefaultConfigurationIsVisible = 0;")
add("\t\t\tdefaultConfigurationName = Release;")
add("\t\t};")
add(f"\t\t{TEST_LIST} /* Build configuration list for PBXNativeTarget \"MyResumeUITests\" */ = {{")
add("\t\t\tisa = XCConfigurationList;")
add("\t\t\tbuildConfigurations = (")
add(f"\t\t\t\t{TEST_DEBUG} /* Debug */,")
add(f"\t\t\t\t{TEST_RELEASE} /* Release */,")
add("\t\t\t);")
add("\t\t\tdefaultConfigurationIsVisible = 0;")
add("\t\t\tdefaultConfigurationName = Release;")
add("\t\t};")
add("/* End XCConfigurationList section */")

add("\t};")
add("\trootObject = " + PROJECT_ID + " /* Project object */;")
add("}")

ROOT.mkdir(parents=True, exist_ok=True)
(ROOT / "project.pbxproj").write_text("\n".join(L) + "\n")
print("generated:", ROOT / "project.pbxproj", "lines:", len(L) + 1)
print("unique ids:", counter)
