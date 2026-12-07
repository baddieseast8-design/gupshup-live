# Mobile se APK banana (GitHub)

1. github.com par New repository banayein (Public), "Add a README" par tick.
2. Repo mein: Add file -> Upload files -> gupshup-live.zip chunein -> Commit changes.
3. Add file -> Create new file. Naam likhein: .github/workflows/build.yml
4. Neeche wala text paste karein -> Commit changes.
5. Actions tab mein "Build APK" chalega (10-15 minute).
6. Mukammal hone par repo ke Releases mein app-release.apk milegi.

```yaml
name: Build APK
on:
  push:
  workflow_dispatch:
permissions:
  contents: write
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Zip kholna
        run: |
          Z=$(ls *.zip 2>/dev/null | head -1)
          if [ -n "$Z" ]; then
            unzip -o -q "$Z" && rm -rf gupshup/.github && cp -r gupshup/. . && rm -rf gupshup "$Z"
            git config user.name github-actions && git config user.email actions@github.com
            git add -A && git commit -m "Project files" && git push
          fi
          [ -d app ] || { echo "Pehle zip upload karein"; exit 1; }
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
      - name: APK banana
        working-directory: app
        run: |
          flutter create --org com.gupshuplive --platforms android .
          dart run tool/setup_platforms.dart
          flutter pub get
          flutter build apk --release
      - uses: softprops/action-gh-release@v2
        with:
          tag_name: apk-${{ github.run_number }}
          name: Gupshup Live APK ${{ github.run_number }}
          files: app/build/app/outputs/flutter-apk/app-release.apk
```
