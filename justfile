flutter := "mise exec flutter@3.38.10 -- flutter"
java_home := env("JAVA_HOME_25", home_directory() / ".local/share/mise/installs/java/temurin-25")
gradle := "env -u LD_LIBRARY_PATH JAVA_HOME=" + java_home + " ./gradlew -Dorg.gradle.jvmargs='-Xmx8g -XX:MaxMetaspaceSize=1g -XX:+UseParallelGC -Dfile.encoding=UTF-8'"

# List commands.
default:
    @just --list

# Static analyze Flutter code.
check:
    {{flutter}} analyze

# Build the Linux x64 release bundle.
build-linux:
    {{flutter}} build linux --release

# Launch the Linux release app against the installed Kotlin backend (or local build/backend).
run: build-linux
    ./build/linux/x64/release/bundle/metrolist_flutter

# Build the isolated Kotlin v14 backend and launch Flutter UI with it.
dev backup="": build-linux
    chmod +x scripts/prepare
    ./scripts/prepare
    mkdir -p -m 700 profile
    touch profile/portable.txt
    cd build/backend && APPIMAGE="$(realpath ../../profile/player)" METROLIST_BACKUP="{{backup}}" METROLIST_MYGO="$(realpath ../../build/linux/x64/release/bundle/metrolist_flutter)" {{gradle}} --no-configuration-cache :desktopApp:run

# Build and stage the per-user Windows installer.
[windows]
build-exe:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/build-exe.ps1

# Install the current Windows build over the previous version.
[windows]
update-exe: build-exe
    powershell.exe -NoProfile -Command "Start-Process -Wait (Get-ChildItem _apk/*.exe | Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName"

# Fetch the Windows installer for the pushed commit.
[linux]
ci-exe:
    bash scripts/ci-exe

# Bundle the pinned engine with the Linux release for a standalone installation.
bundle-linux: build-linux
    ./scripts/prepare
    cd build/backend && {{gradle}} --no-configuration-cache :desktopApp:createDistributable
    cp -a build/backend/desktopApp/build/compose/binaries/main/app/Metrolist/. build/linux/x64/release/bundle/backend/
    python3 scripts/linux-classpath.py build/linux/x64/release/bundle/backend
    cp LICENSE PLUS_NOTICES.md README.md build/linux/x64/release/bundle/
