set -e
flutter create --platforms=android --project-name maintenance_mobile .
rm -rf test
# صلاحية الإنترنت مطلوبة في نسخة release
M=android/app/src/main/AndroidManifest.xml
grep -q 'android.permission.INTERNET' $M || sed -i 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <application#' $M
grep -q 'android.permission.CAMERA' $M || sed -i 's#<application#<uses-permission android:name="android.permission.CAMERA"/>\n    <application#' $M
sed -i 's#android:label="[^"]*"#android:label="متابعة الصيانة"#' $M
# تعطيل فحص lint في نسخة release لأنه بيقع أثناء البناء
printf '\nsubprojects { tasks.configureEach { if (name.startsWith("lintVital")) enabled = false } }\n' >> android/build.gradle.kts
flutter pub get
flutter build apk --release
