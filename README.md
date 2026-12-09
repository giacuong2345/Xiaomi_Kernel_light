# Xiaomi Kernel – light (MT6833)

Kernel Android non-GKI (Linux 4.19) cho **POCO M4 5G / Redmi 10 5G / Redmi 11 Prime 5G / Redmi Note 11E** (codename `light`, chip MediaTek Dimensity 700 – MT6833), dựa trên mã nguồn kernel Android U mà Xiaomi công bố.

Bộ tính năng được port từ [android_kernel_xiaomi_sm8250_new](https://github.com/giacuong2345/android_kernel_xiaomi_sm8250_new).

## ⚠️ Cảnh báo

Kernel đang trong quá trình phát triển và **chưa được kiểm thử boot đầy đủ trên máy thật**. Trước khi flash, hãy sao lưu `boot.img` gốc để có thể khôi phục nếu máy không khởi động được. Bạn tự chịu trách nhiệm khi sử dụng.

## Mục lục

- [Tính năng](#tính-năng)
- [Ép xung GPU (tuỳ chọn)](#ép-xung-gpu-tuỳ-chọn)
- [Thiết bị hỗ trợ](#thiết-bị-hỗ-trợ)
- [Cài đặt](#cài-đặt)
- [Build bằng GitHub Actions](#build-bằng-github-actions)
- [Build thủ công](#build-thủ-công)
- [Chưa port / khác biệt so với sm8250_new](#chưa-port--khác-biệt-so-với-sm8250_new)
- [Ghi công](#ghi-công)

## Tính năng

**Root & bảo mật**

1. [BakaSU](https://github.com/Baka-SU/BakaSU) (KernelSU) + [SuSFS](https://gitlab.com/simonpunk/susfs4ksu) (hook inline) + [NoMount](https://github.com/maxsteeel/nomount) – chỉ có ở bản KSU. Tự cài BakaSU Manager. Bản NoKernelSU dùng được với Magisk/APatch.
2. [Baseband-guard (BBG)](https://github.com/vc-teahouse/Baseband-guard) – chặn ghi trái phép vào các phân vùng baseband/quan trọng.
3. [VPNHide Next](https://github.com/soranerai/vpnhide_next_backend) – ẩn các interface VPN khỏi socket/netlink/route/fib/bpf (`CONFIG_VPNHIDE=y`), bật cho cả AOSP và MIUI.

**Lập lịch CPU / I/O**

4. [BORE](https://github.com/firelzrd/bore-scheduler) 7.0.0 (Burst-Oriented Response Enhancer) – ưu tiên tác vụ tương tác, giao diện mượt hơn khi nền nặng (`CONFIG_SCHED_BORE=y`).
5. [POC](https://github.com/firelzrd/poc-selector) 3.0.2 (Piece-Of-Cake) – chọn CPU rảnh nhanh khi đánh thức tác vụ (`CONFIG_SCHED_POC_SELECTOR=y`). Phần xếp CPU theo năng lượng (EAS) của MediaTek vẫn giữ nguyên.
6. Governor [reflex](https://github.com/firelzrd/reflex) – có sẵn để chọn, mặc định vẫn là `schedutil`.
7. [ADIOS](https://github.com/firelzrd/adios) 3.3.0 (Adaptive Deadline I/O Scheduler) – I/O scheduler mặc định (`CONFIG_MQ_IOSCHED_DEFAULT_ADIOS=y`).

**Bộ nhớ**

8. [LE9EC](https://github.com/hakavlad/le9-patch) – bảo vệ working set: `vm.anon_min_kbytes=131072`, `vm.clean_low_kbytes=524288`, `vm.clean_min_kbytes=204800`.
9. zRAM hỗ trợ LZ4KDR (`CONFIG_CRYPTO_LZ4KDR=y`, không phải mặc định) bên cạnh các thuật toán sẵn có.

**Mạng**

10. BBRv3 làm TCP congestion control mặc định (`CONFIG_DEFAULT_TCP_CONG="bbr3"`), kèm qdisc `fq`.

**Khác**

11. NTSYNC – mô phỏng các primitive đồng bộ của Windows NT cho Wine/Proton (`CONFIG_NTSYNC=y`).
12. [Re:Kernel](https://github.com/Sakion-Team/Re-Kernel) – thông báo binder/signal cho các app quản lý đóng băng (chỉ bản **AOSP**).
13. Droidspaces (hỗ trợ container LXC/Docker) – tuỳ chọn khi build.
14. Ép xung GPU lên 1068 MHz – tuỳ chọn khi build, mặc định **tắt** (xem bên dưới).
15. Build được bằng Clang 16 (ZyC), có hoặc không LTO/CFI.

## Ép xung GPU (tuỳ chọn)

Dimensity 700 (MT6833) và Dimensity 810 (MT6833T) là cùng một con chip. Bản 700 bị giới hạn GPU Mali-G57 MC2 ở **955 MHz**, nhưng bảng xung/điện áp trong driver đã có sẵn mức **1068 MHz @ 0,85 V** mà MediaTek dùng cho Dimensity 810.

Bật `CONFIG_LIGHT_GPU_OC` (tham số `gpuoc` khi build, hoặc ô **gpu_oc** trong workflow) sẽ mở khoá toàn bộ bảng đó:

| | Gốc | Ép xung |
|---|---|---|
| GPU tối đa | 955 MHz | 1068 MHz (+~12%) |
| CPU | không đổi | không đổi |

Lưu ý: máy sẽ nóng hơn và hao pin hơn khi chơi game. Khi chơi lâu, giới hạn nhiệt có thể ăn bớt phần hiệu năng tăng thêm. Bản build có ép xung sẽ có hậu tố `_GPUOC` trong tên file zip.

## Thiết bị hỗ trợ

| Codename | Thiết bị |
|----------|----------|
| light | POCO M4 5G / Redmi 10 5G / Redmi 11 Prime 5G / Redmi Note 11E |

ROM: MIUI/HyperOS gốc và các ROM AOSP (LineageOS, …). Một file zip chứa cả hai kernel. Trình cài tự chọn theo `ro.build.flavor`: dòng `missi*`/`qssi*` thì dùng kernel MIUI, còn lại dùng kernel AOSP.

## Cài đặt

1. Tải file zip `Light_*_anykernel3_*.zip` từ mục **Releases** hoặc từ artifact của GitHub Actions.
2. Flash qua recovery (TWRP/OrangeFox) hoặc ứng dụng flash AnyKernel3 (Kernel Flasher, FKM, …).
3. Khởi động lại. Nếu dùng bản KSU, cài thêm BakaSU Manager.

## Build bằng GitHub Actions

Vào tab **Actions**:

- **Build Kernel (light)** – build một bản:
  - `ksu`: bật BakaSU + SuSFS + NoMount
  - `droidspaces`: bật hỗ trợ LXC/Docker
  - `target_os`: `aosp`, `miui` hoặc `both`
  - `lto`: bật Clang LTO/CFI (build chậm hơn)
  - `gpu_oc`: ép xung GPU lên 1068 MHz
- **Build All Variants** – build song song bản KSU và NoKSU (cả AOSP + MIUI), có thể tự tạo Release.

> Workflow chỉ hiện nút **Run workflow** khi file workflow có trên nhánh mặc định của repo.

## Build thủ công

Yêu cầu: Ubuntu 22.04/24.04 và các gói build kernel thông thường (`bc bison flex libssl-dev libelf-dev lz4 zip python3 …`). Cần [ZyC Clang 16](https://github.com/ZyCromerZ/Clang) giải nén vào `~/zyc-clang`.

```bash
bash build_kernel.sh [ksu] [droidspaces] [nolto] [gpuoc] [aosp|miui]
```

Ví dụ: bản KSU, không LTO, ép xung GPU, chỉ build cho MIUI:

```bash
bash build_kernel.sh ksu nolto gpuoc miui
```

Script tự tải BakaSU, NoMount, Baseband-guard và AnyKernel3, rồi tạo file zip flash được ở thư mục gốc.

## Chưa port / khác biệt so với sm8250_new

- **Millet** (bản MIUI): cần các vendor hook binder của kernel 5.10, nên chưa port. Re:Kernel chỉ bật cho bản AOSP.
- **Backport BPF 5.15, binder 5.10, clone3**: chưa port do rủi ro cao trên kernel MTK 4.19.191.
- **BBRv3**: kernel 4.19.191 không có mô hình EDT (`tcp_wstamp_ns`), nên BBRv3 coi thời điểm gửi gói kế tiếp là "ngay lập tức".

## Ghi công

- Xiaomi / MediaTek – mã nguồn kernel gốc.
- [android_kernel_xiaomi_sm8250_new](https://github.com/giacuong2345/android_kernel_xiaomi_sm8250_new) và các tác giả trong đó.
- firelzrd (BORE, POC, ADIOS, reflex, LZ4KDR), simonpunk (SuSFS), đội BakaSU, maxsteeel (NoMount), vc-teahouse (Baseband-guard), Sakion-Team (Re:Kernel), hakavlad (le9), JackA1ltman (bản vá SuSFS cho 4.19), osm0sis (AnyKernel3) và cộng đồng mã nguồn mở.
