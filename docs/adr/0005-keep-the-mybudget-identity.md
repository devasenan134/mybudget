# Keep the MyBudget identity under the Margin name

The app was renamed from MyBudget to Margin in 1.1.0, but only the displayed name changed. The package id `com.devasenan134.mybudget`, the GitHub repository and the download name `MyBudget-android-arm64-build-N.apk` stay. Android treats a new package id as a different app, which would strand the user's on-device data ([ADR 0001](0001-keep-financial-data-on-device.md)), and installed copies find updates by that repository and file name. Don't rename them to match the brand.
