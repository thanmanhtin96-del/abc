# Ứng dụng Quản Lý 4 Quỹ Chi Tiêu - Màn Hình Khóa Xiaomi 15 (HyperOS)

## Tính năng chính
1. **Tự nhập hạn mức cho 4 quỹ:**
   - Chi phí thiết yếu cố định
   - Chi phí linh hoạt & hưởng thụ
   - Quỹ dự phòng & mục tiêu ngắn hạn
   - Tiết kiệm & đầu tư dài hạn
2. **Giao diện Dark Mode OLED ($1200 \times 2670$ px):** Tối ưu riêng cho màn hình Xiaomi 15, chừa khoảng trống nửa trên cho đồng hồ HyperOS, hiển thị bảng 4 quỹ và thanh tiến độ ở nửa dưới.
3. **Tự động cập nhật màn hình khóa:** Mỗi khi lưu hạn mức hoặc ghi nhận khoản chi mới, app tự động vẽ lại bảng và đẩy thẳng lên màn hình khóa thông qua `WallpaperManager.FLAG_LOCK`.

---

## Cách xuất file APK nhanh nhất (Không cần cài Android Studio)
1. Tạo một repository mới trên **GitHub** (để chế độ Private hoặc Public đều được).
2. Giải nén file ZIP này và tải toàn bộ thư mục lên repository đó.
3. Trên GitHub, bấm vào tab **Actions** -> chọn workflow **Build Xiaomi 15 Budget APK** -> bấm **Run workflow**.
4. Chờ khoảng 3–4 phút để GitHub tự động biên dịch -> tải file **`QuanLy4Quy-Xiaomi15-APK`** (bên trong có file `app-release.apk`) về điện thoại Xiaomi 15 để cài đặt.

## Cách build trực tiếp trên máy tính (Nếu đã cài Flutter)
```bash
flutter create --org com.example --project-name xiaomi15_budget_lockscreen --platforms android .
cp -f custom_android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
cp -f custom_android/MainActivity.kt android/app/src/main/kotlin/com/example/xiaomi_budget/MainActivity.kt
flutter pub get
flutter build apk --release
```
File APK sẽ nằm tại: `build/app/outputs/flutter-apk/app-release.apk`.

## Thiết lập bắt buộc trên Xiaomi 15 (HyperOS) sau khi cài APK
1. Mở **Cài đặt -> Ứng dụng -> Quản lý ứng dụng -> Quản Lý 4 Quỹ**.
2. Bật **Tự khởi chạy (Autostart)**.
3. Vào **Tiết kiệm pin** -> chọn **Không hạn chế (No restrictions)**.
4. Vào **Quyền khác (Other permissions)** -> bật **Thay đổi hình nền / Hiển thị trên màn hình khóa**.
