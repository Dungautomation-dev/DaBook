# DaBook — Ứng Dụng Đọc Sách Đa Định Dạng Tối Giản Cho iPadOS

**DaBook** là ứng dụng đọc sách Native iPadOS (SwiftUI) với giao diện kệ sách vô tận tối giản, hỗ trợ gần như toàn bộ các định dạng sách điện tử phổ biến hiện nay (DRM-free).

## Tính năng nổi bật
- **Đa định dạng toàn diện**: `PDF`, `EPUB`, `MOBI`, `PRC`, `AZW`, `AZW3`, `KF8`, `FB2`, `FB2.ZIP`, `CBZ`, `CBR`, `CBT`, `DJVU`, `TXT`, `MD`, `RTF`, `HTML`, `DOCX`.
- **Kệ sách vô tận tối giản**: Cuộn mượt 120Hz, tự co giãn cột theo iPad ngang/dọc/Split View, hiển thị bìa sách & tiến độ đọc.
- **Phân loại thể loại kết hợp**: Tự tạo/chỉnh sửa thể loại thủ công + tự động phân loại theo tên thư mục con khi copy sách vào thư mục theo dõi.
- **Đa kênh nhập sách**:
  - Nút **`+`** chọn file trực tiếp.
  - Thư mục mặc định **Tệp (Files) → Trên iPad của tôi → DaBook**.
  - Chọn thêm **thư mục tùy chọn** trên iPad / iCloud Drive / OneDrive / Google Drive (qua ứng dụng Tệp).
  - Kết nối trực tiếp kho **WebDAV** (Synology NAS, Nextcloud, Calibre-Web, Koofr...).
- **Theme Sáng / Tối / Hệ thống** cho kệ sách và nền **Sáng / Giấy (Sepia) / Tối** khi đọc.
- **Đầy đủ công cụ đọc**: Ghi nhớ vị trí đọc, Bookmark có ghi chú, Mục lục (TOC), Tìm kiếm toàn văn trong sách.

---

## Cách Build File `.ipa` Từ Windows (Tự Động Qua GitHub Actions)

### Bước 1: Đẩy mã nguồn lên GitHub
```powershell
cd "e:\OneDrive\Vibe Coding\Antigravity\App Store\DaBook"
git init
git add .
git commit -m "Initial DaBook iPadOS app"
git branch -M main
git remote add origin https://github.com/<TEN_GITHUB_CUA_BAN>/DaBook.git
git push -u origin main
```

Sau khi push, mở tab **Actions** trên GitHub → chọn workflow **Build DaBook iPadOS IPA**. Khi chạy xong, vào mục **Artifacts** để tải gói **`DaBook-iPadOS-IPA`**.

### Bước 2: Cài `.ipa` lên iPad

#### Cách 1: Ký sẵn tự động trên GitHub Actions (Chuyển `.ipa` vào iPad cài ngay)
Nếu bạn có chứng chỉ Apple Developer hoặc chứng chỉ UDID (`.p12` + `.mobileprovision`), vào **Settings → Secrets and variables → Actions** trên repo GitHub và thêm 4 biến sau:
- `P12_CERTIFICATE_BASE64`: Nội dung file `.p12` mã hóa Base64
- `P12_PASSWORD`: Mật khẩu file `.p12`
- `PROVISIONING_PROFILE_BASE64`: Nội dung file `.mobileprovision` mã hóa Base64
- `APPLE_TEAM_ID`: Mã Team ID (10 ký tự)

Lệnh PowerShell trên Windows để lấy chuỗi Base64:
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("cert.p12")) | Set-Clipboard
```
Khi chạy Actions, hệ thống sẽ xuất sẵn file **`DaBook-signed.ipa`** đã ký hoàn chỉnh.

#### Cách 2: Cài miễn phí 100% không cần chứng chỉ trả phí
- Tải **`DaBook-unsigned.ipa`** từ GitHub Actions Artifacts.
- Cài bằng **[Sideloadly](https://sideloadly.io/)** trên Windows (cắm cáp iPad, kéo thả file `.ipa`, nhập Apple ID thường → bấm Start) hoặc dùng **[SideStore](https://sidestore.io/)** ngay trên iPad.
- Nếu iPad đang dùng **TrollStore**, dùng trực tiếp file **`DaBook-adhoc.ipa`**.
