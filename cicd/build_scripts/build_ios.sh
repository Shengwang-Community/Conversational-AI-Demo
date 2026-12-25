# convo ai cn cicd
export LANG=en_US.UTF-8

export PATH=$PATH:/opt/homebrew/bin

# Set global variables
if [ -z "$WORKSPACE" ]; then
    export WORKSPACE=$(pwd)/cicd/iosExport
    export LOCALPACKAGE="true"
    mkdir -p $WORKSPACE
fi

if [ -z "$build_date" ]; then
    export build_date=$(date +%Y%m%d)
fi

if [ -z "$build_time" ]; then
    export build_time=$(date +%H%M%S)
fi

CURRENT_PATH=$PWD
# Project target name
PROJECT_NAME=Agent
TARGET_NAME=Agent-cn

# Get project directory
PROJECT_PATH="${CURRENT_PATH}/iOS"
if [ ! -d "${PROJECT_PATH}" ]; then
    echo "Error: iOS directory not found: ${PROJECT_PATH}"
    echo "Build failed: iOS project directory does not exist"
    exit 1
fi

if [ -z "$IOS_APPSTORE_DEVELOPER_DIR" ]; then
    export IOS_APPSTORE_DEVELOPER_DIR="/Applications/Xcode_26.3.app/Contents/Developer"
fi

# Both test and App Store packages are distributed through TestFlight.
if [ -d "$IOS_APPSTORE_DEVELOPER_DIR" ]; then
    export DEVELOPER_DIR="$IOS_APPSTORE_DEVELOPER_DIR"
else
    echo "Error: TestFlight build requires Xcode 26.3, but IOS_APPSTORE_DEVELOPER_DIR was not found: $IOS_APPSTORE_DEVELOPER_DIR"
    exit 1
fi

if [ -z "$toolbox_url" ]; then
    export toolbox_url="https://service.apprtc.cn/toolbox"
fi

if [[ "${toolbox_url}" != *"https://"* ]]; then
    toolbox_url="https://${toolbox_url}"
fi

# Select corresponding APP_ID based on toolbox_url keywords
if [[ "${toolbox_url}" == *"dev"* ]]; then
    echo "Using development environment APP_ID (dev)"
    if [ -n "$APP_ID_DEV" ]; then
        APP_ID=${APP_ID_DEV}
    else
        echo "Warning: APP_ID_DEV environment variable not set"
    fi
elif [[ "${toolbox_url}" == *"staging"* ]]; then
    echo "Using staging environment APP_ID (staging)"
    if [ -n "$APP_ID_STAGING" ]; then
        APP_ID=${APP_ID_STAGING}
    else
        echo "Warning: APP_ID_STAGING environment variable not set"
    fi
else
    echo "Using production environment APP_ID (prod)"
    if [ -n "$APP_ID_PROD" ]; then
        APP_ID=${APP_ID_PROD}
    else
        echo "Warning: APP_ID_PROD environment variable not set"
    fi
fi

if [ -z "$APP_ID" ]; then
    echo "Warning: All APP_ID environment variables are not set, using default empty value"
    APP_ID=""
fi

if [ "$upload_app_store" = "true" ]; then
    export method="app-store"
    echo "Setting export method to: app-store (app-store package)"
else
    export method="development"
    echo "Setting export method to: development (test package)"
fi

if [ -z "$bundle_id" ]; then
    export bundle_id="cn.shengwang.convoai"
fi

echo Package_Publish: $Package_Publish
echo is_tag_fetch: $is_tag_fetch
echo arch: $arch
echo source_root: %source_root%
echo output: /tmp/jenkins/${project}_out
echo build_date: $build_date
echo build_time: $build_time
echo pwd: `pwd`
echo sdk_url: $sdk_url
echo toolbox_url: $toolbox_url
echo "APP_ID: ${APP_ID}"
echo "bundle_id: ${bundle_id}"
# Check key environment variables
echo "Checking iOS build environment variables:"
echo "DEVELOPER_DIR: ${DEVELOPER_DIR}"
echo "Xcode version: $(xcodebuild -version | head -n 1)"
echo "Swift version: $(swift --version | head -n 1)"
echo "Ruby version: $(ruby --version)"
echo "CocoaPods version: $(pod --version)"

echo PROJECT_PATH: $PROJECT_PATH
echo TARGET_NAME: $TARGET_NAME
echo pwd: $CURRENT_PATH

# Download environment configuration file
echo "Starting to download environment configuration file..."
ASSETS_DIR="${PROJECT_PATH}/Common/Common/Assets"
mkdir -p "${ASSETS_DIR}"

# Ensure dev_env_config_url contains https:// prefix
if [[ ! -z ${dev_env_config_url} ]]; then
    if [[ "${dev_env_config_url}" != *"https://"* ]]; then
        # If URL doesn't contain https:// prefix, add it
        dev_env_config_url="https://${dev_env_config_url}"
        echo "Adding https prefix to config file URL: ${dev_env_config_url}"
    fi

    echo "Downloading environment config file: ${dev_env_config_url}"
    curl -L -v -H "X-JFrog-Art-Api:${JFROG_API_KEY}" -o "${ASSETS_DIR}/dev_env_config.json" "${dev_env_config_url}" || exit 1
    echo "Environment config file downloaded, saved to ${ASSETS_DIR}/dev_env_config.json"
else
    echo "dev_env_config_url not specified, skipping environment config file download"
fi

PODFILE_PATH=${PWD}"/iOS/Podfile"

# Replace the published RTC pod with the SDK archive passed through sdk_url.
# Every step fails the build instead of silently falling back to CocoaPods.
if [[ -n "${sdk_url:-}" && "${sdk_url}" != 'none' ]]; then
    sdk_workdir="$(mktemp -d "${TMPDIR:-/tmp}/convoai-ios-sdk.XXXXXXXX")" || exit 1
    trap 'rm -rf -- "$sdk_workdir"' EXIT

    echo "Downloading RTC SDK: ${sdk_url}"
    curl -fL -H "X-JFrog-Art-Api:${JFROG_API_KEY}" -o "${sdk_workdir}/sdk.zip" "${sdk_url}" || exit 1
    mkdir -p "${sdk_workdir}/unpacked"
    unzip -o -q "${sdk_workdir}/sdk.zip" -d "${sdk_workdir}/unpacked" || exit 1

    sdk_libs=""
    for sdk_root in "${sdk_workdir}/unpacked" "${sdk_workdir}"/unpacked/*; do
        [[ -d "$sdk_root" ]] || continue
        case "${sdk_root##*/}" in
            unpacked|*Agora*|*Shengwang*) ;;
            *) continue ;;
        esac
        candidate="${sdk_root}/libs"
        [[ -d "${candidate}/AgoraRtcKit.xcframework" ]] || continue
        if [[ -n "$sdk_libs" ]]; then
            echo "ERROR: SDK archive contains multiple Agora or Shengwang packages with libs/AgoraRtcKit.xcframework." >&2
            exit 1
        fi
        sdk_libs="$candidate"
    done
    if [[ -z "$sdk_libs" ]]; then
        echo "ERROR: libs/AgoraRtcKit.xcframework is missing from the SDK archive (Agora or Shengwang package)." >&2
        exit 1
    fi
    echo "RTC SDK libs: ${sdk_libs}"

    rm -rf "${PROJECT_PATH}/libs"
    cp -R "$sdk_libs" "${PROJECT_PATH}/libs" || exit 1

    SDK_PODSPEC="${PROJECT_PATH}/sdk.podspec"
    if [[ ! -f "$SDK_PODSPEC" ]]; then
        echo "ERROR: Podspec for the downloaded SDK is missing: ${SDK_PODSPEC}" >&2
        exit 1
    fi
    sdk_pod_name="$(sed -n 's/.*spec\.name[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "$SDK_PODSPEC" | head -n 1)"
    if [[ -z "$sdk_pod_name" ]]; then
        echo "ERROR: Cannot read spec.name from ${SDK_PODSPEC}" >&2
        exit 1
    fi

    # The Podfile pod name must match spec.name in sdk.podspec, so derive it
    # instead of hard-coding "sdk". Matching only the pinned RTC pod line keeps
    # the commented :path example intact.
    sed -i '' -E "s#^([[:space:]]*)pod '([A-Za-z0-9_]*RtcEngine[A-Za-z0-9_]*)'.*#\1pod '${sdk_pod_name}', :path => 'sdk.podspec'#g" "$PODFILE_PATH"
    if ! grep -qE "^[[:space:]]*pod '${sdk_pod_name}', :path => 'sdk.podspec'" "$PODFILE_PATH"; then
        echo "ERROR: Podfile was not switched to the downloaded SDK (${sdk_pod_name})." >&2
        exit 1
    fi
    echo "Podfile now uses the downloaded SDK: $(grep -n "pod '${sdk_pod_name}', :path" "$PODFILE_PATH" | tail -n 1)"
fi

cd ${PROJECT_PATH}
pod install --repo-update

if [ $? -eq 0 ]; then
    echo "success"
else
    echo "failed"
    exit 1
fi

# Read version number from project configuration
export release_version=$(xcodebuild -workspace "${PROJECT_PATH}/${PROJECT_NAME}.xcworkspace" -scheme "${TARGET_NAME}" -showBuildSettings | grep "MARKETING_VERSION" | cut -d "=" -f 2 | tr -d " ")
if [ -z "$release_version" ]; then
    echo "Error: Unable to read version number from project configuration"
    exit 1
fi
echo "Version number read from project configuration: ${release_version}"

export BUILD_VERSION=$(xcodebuild -workspace "${PROJECT_PATH}/${PROJECT_NAME}.xcworkspace" -scheme "${TARGET_NAME}" -showBuildSettings | grep "CURRENT_PROJECT_VERSION" | head -n 1 | cut -d "=" -f 2 | tr -d " ")
if [ -z "$BUILD_VERSION" ]; then
    echo "Error: Unable to read build number from project configuration"
    exit 1
fi
echo "Build number read from project configuration: ${BUILD_VERSION}"

export ARTIFACT_TIMESTAMP=$(date +%Y%m%d%H%M%S)
echo "Artifact timestamp: ${ARTIFACT_TIMESTAMP}"

KEYCENTER_PATH=${PROJECT_PATH}"/"${PROJECT_NAME}"/KeyCenter.swift"

# Build environment
CONFIGURATION='Release'

# Signing configuration
if [[ "$bundle_id" == *"test"* ]]; then
    PROVISIONING_PROFILE="shengwang_convoai_test"
    CODE_SIGN_IDENTITY="Apple Distribution"
    DEVELOPMENT_TEAM="48TB6ZZL5S"
    PLIST_PATH="${CURRENT_PATH}/cicd/build_scripts/ios_export_store_test.plist"
else
    PROVISIONING_PROFILE="shengwang_convoai_appstore"
    CODE_SIGN_IDENTITY="Apple Distribution"
    DEVELOPMENT_TEAM="48TB6ZZL5S"
    PLIST_PATH="${CURRENT_PATH}/cicd/build_scripts/ios_export_store_prod.plist"
fi

# Artifact name
export ARTIFACT_NAME="ShengWang_Conversational_Al_Engine_Demo_for_iOS_${PROVISIONING_PROFILE}_v${release_version}_${BUILD_VERSION}_${ARTIFACT_TIMESTAMP}"

# Project file path
APP_PATH="${PROJECT_PATH}/${PROJECT_NAME}.xcworkspace"

# Project configuration path
PBXPROJ_PATH="${PROJECT_PATH}/${PROJECT_NAME}.xcodeproj/project.pbxproj"
echo PBXPROJ_PATH: $PBXPROJ_PATH

# Verify file existence
echo "Verifying file and directory existence:"
if [ ! -e "${APP_PATH}" ]; then
    echo "Error: Project file not found: ${APP_PATH}"
    # Search for workspace files
    find ${PROJECT_PATH} -name "*.xcworkspace"
    exit 1
fi

if [ ! -f "${PBXPROJ_PATH}" ]; then
    echo "Error: Project configuration file not found: ${PBXPROJ_PATH}"
    # Search for project.pbxproj files
    find ${PROJECT_PATH} -name "project.pbxproj" -type f
    exit 1
fi

security unlock-keychain -p "123456" ~/Library/Keychains/login.keychain
# Main project configuration
sed -i '' "s|PRODUCT_BUNDLE_IDENTIFIER = .*;|PRODUCT_BUNDLE_IDENTIFIER = \"${bundle_id}\";|g" $PBXPROJ_PATH
sed -i '' "s|CODE_SIGN_STYLE = .*;|CODE_SIGN_STYLE = \"Manual\";|g" $PBXPROJ_PATH
sed -i '' "s|DEVELOPMENT_TEAM = .*;|DEVELOPMENT_TEAM = \"${DEVELOPMENT_TEAM}\";|g" $PBXPROJ_PATH
sed -i '' "s|PROVISIONING_PROFILE_SPECIFIER = .*;|PROVISIONING_PROFILE_SPECIFIER = \"${PROVISIONING_PROFILE}\";|g" $PBXPROJ_PATH
sed -i '' "s|CODE_SIGN_IDENTITY = .*;|CODE_SIGN_IDENTITY = \"${CODE_SIGN_IDENTITY}\";|g" $PBXPROJ_PATH

sed -i '' "s|PRODUCT_BUNDLE_IDENTIFIER = .*;|PRODUCT_BUNDLE_IDENTIFIER = \"${bundle_id}\";|g" $PBXPROJ_PATH
sed -i '' "s|CODE_SIGN_STYLE = .*;|CODE_SIGN_STYLE = \"Manual\";|g" $PBXPROJ_PATH
sed -i '' "s|DEVELOPMENT_TEAM = .*;|DEVELOPMENT_TEAM = \"${DEVELOPMENT_TEAM}\";|g" $PBXPROJ_PATH
sed -i '' "s|PROVISIONING_PROFILE_SPECIFIER = .*;|PROVISIONING_PROFILE_SPECIFIER = \"${PROVISIONING_PROFILE}\";|g" $PBXPROJ_PATH
sed -i '' "s|CODE_SIGN_IDENTITY = .*;|CODE_SIGN_IDENTITY = \"${CODE_SIGN_IDENTITY}\";|g" $PBXPROJ_PATH

# Read APPID environment variable
echo AGORA_APP_ID:$APP_ID

echo PROJECT_PATH: $PROJECT_PATH
echo PROJECT_NAME: $PROJECT_NAME
echo TARGET_NAME: $TARGET_NAME
echo KEYCENTER_PATH: $KEYCENTER_PATH
echo APP_PATH: $APP_PATH
echo PLIST_PATH: $PLIST_PATH

# Modify Keycenter file
# Use sed to replace parameters in KeyCenter.swift
if [ -n "$APP_ID" ]; then
    sed -i '' "s|static let AG_APP_ID: String = .*|static let AG_APP_ID: String = \"$APP_ID\"|g" $KEYCENTER_PATH
fi
if [ -n "$toolbox_url" ]; then
    sed -i '' "s|static let TOOLBOX_SERVER_HOST: String = .*|static let TOOLBOX_SERVER_HOST: String = \"$toolbox_url\"|g" $KEYCENTER_PATH
fi

# Modify IS_OPEN_SOURCE to false
sed -i '' "s|static var IS_OPEN_SOURCE: Bool = .*|static var IS_OPEN_SOURCE: Bool = false|g" $KEYCENTER_PATH
echo "Check modification results："
grep "static var IS_OPEN_SOURCE" $KEYCENTER_PATH

# Archive path
ARCHIVE_PATH="${WORKSPACE}/${TARGET_NAME}_${BUILD_VERSION}.xcarchive"

# Build and archive
echo "Starting build and archive..."
xcodebuild clean -workspace "${APP_PATH}" -scheme "${TARGET_NAME}" -configuration "${CONFIGURATION}" -quiet
xcodebuild CODE_SIGN_STYLE="Manual" \
    -workspace "${APP_PATH}" \
    -scheme "${TARGET_NAME}" \
    clean \
    CODE_SIGNING_REQUIRED=NO \
    CODE_SIGNING_ALLOWED=NO \
    -configuration "${CONFIGURATION}" \
    archive \
    -archivePath "${ARCHIVE_PATH}" \
    -destination 'generic/platform=iOS' \
    DEBUG_INFORMATION_FORMAT=dwarf-with-dsym \
    -quiet || exit

# Create export directory
EXPORT_PATH="${WORKSPACE}/output"
# Clean existing export directory
if [ -d "${EXPORT_PATH}" ]; then
    echo "Cleaning existing export directory: ${EXPORT_PATH}"
    rm -rf "${EXPORT_PATH}"
fi
mkdir -p "${EXPORT_PATH}"

# Export IPA
echo "Starting IPA export..."
xcodebuild -exportArchive \
    -archivePath "${ARCHIVE_PATH}" \
    -exportPath "${EXPORT_PATH}" \
    -exportOptionsPlist "${PLIST_PATH}" \
    -allowProvisioningUpdates

cd ${WORKSPACE}

# Create temporary directory for packaging files
PACKAGE_DIR="${WORKSPACE}/package_temp"
mkdir -p "${PACKAGE_DIR}"

# Copy IPA and dSYM to temporary directory
if [ -f "${EXPORT_PATH}/${TARGET_NAME}.ipa" ]; then
    cp "${EXPORT_PATH}/${TARGET_NAME}.ipa" "${PACKAGE_DIR}/${ARTIFACT_NAME}.ipa"
else
    echo "Error: IPA file not found!"
    exit 1
fi

# upload ipa to appstore
if [ "$LOCALPACKAGE" != "true" ]; then
    if [ "$upload_app_store" = "true" ]; then
        echo "Uploading IPA to App Store..."
        UPLOAD_RESULT=$(xcrun altool --upload-app \
            -f "${PACKAGE_DIR}/${ARTIFACT_NAME}.ipa" \
            -u "${IOS_APPSTORE_USER}" \
            -p "${IOS_APPSTORE_PASSW}" \
            -t ios 2>&1)
        
        if [ $? -ne 0 ]; then
            echo "Error: Failed to upload IPA to App Store"
            echo "Upload error details:"
            echo "$UPLOAD_RESULT"
            exit 1
        fi
        echo "Successfully uploaded IPA to App Store"
        echo "Upload details:"
        echo "$UPLOAD_RESULT"
    else
        echo "Skipping App Store upload as upload_app_store is not set to true"
    fi
fi

if [ -d "${ARCHIVE_PATH}/dSYMs" ] && [ "$(ls -A "${ARCHIVE_PATH}/dSYMs")" ]; then
    cp -r "${ARCHIVE_PATH}/dSYMs" "${PACKAGE_DIR}/"
else
    echo "Warning: dSYMs directory is empty or does not exist!"
    mkdir -p "${PACKAGE_DIR}/dSYMs"
fi

# Package IPA and dSYM
cd "${PACKAGE_DIR}"
zip -r "${WORKSPACE}/${ARTIFACT_NAME}.zip" ./
cd "${WORKSPACE}"

# Artifact upload is handled by the Jenkins publish stage.

# Clean up files
rm -rf ${TARGET_NAME}_${BUILD_VERSION}.xcarchive
rm -rf ${PACKAGE_DIR}
rm -rf ${EXPORT_PATH}

echo 'Build completed'
