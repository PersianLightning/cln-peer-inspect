<div align="center">

# ⚡ cln-peer-inspect

**ابزار محلی اثر انگشت‌نگاری نودهای لایتنینگ، دیکدر Feature Bitهای BOLT #9 و بررسی تنوع کلاینت‌ها برای Core Lightning (CLN)**

[![Release](https://img.shields.io/github/v/release/PersianLightning/cln-peer-inspect?color=orange&label=version)](https://github.com/PersianLightning/cln-peer-inspect/releases)
[![Core Lightning](https://img.shields.io/badge/Core%20Lightning-CLN-f7931a)](https://github.com/ElementsProject/lightning)
[![Bash](https://img.shields.io/badge/Bash-4.0%2B-4EAA25?logo=gnubash&logoColor=white)](https://www.gnu.org/software/bash/)
[![License: MIT](https://img.shields.io/github/license/PersianLightning/cln-peer-inspect?color=blue)](LICENSE)

🌐 **زبان‌ها:** [English](README.md) | **فارسی**

</div>

---

## معرفی

در پروتکل شبکه لایتنینگ (`BOLT #1` و `BOLT #7`) هیچ فیلدی شبیه `User-Agent` برای اعلام نام نرم‌افزار نود وجود ندارد. ابزار **`cln-peer-inspect`** به اپراتورهای **Core Lightning (CLN)** کمک می‌کند پیش از باز کردن کانال یا برای بررسی کانال‌های فعلی، ویژگی‌های فنی و نوع پیاده‌سازی نود مقابل را **به‌صورت کاملاً محلی** و بدون مراجعه به اکسپلوررهای آنلاین بررسی کنند.

### قابلیت‌های کلیدی

- 🔒 **کاملاً محلی و حافظ حریم خصوصی:** تمام اطلاعات مستقیماً از نود CLN خودتان خوانده می‌شود (`listnodes`، `listpeers`، `listpeerchannels`، `listchannels`) و هیچ درخواستی به بیرون ارسال نمی‌شود.
- 🔍 **دیکدر کامل Feature Bits:** تبدیل رشته هگزادسیمال `features` با هر طولی (بدون خطای سرریز ۶۴ بیتی) به شماره بیت و نام خوانای هر قابلیت به تفکیک اجباری (`Req`) و اختیاری (`Opt`).
- 📊 **تحلیل وزن‌دار و درصدی:** تخمین نوع پیاده‌سازی نود مقابل (**LND**، **CLN**، **Eclair**، **LDK**) همراه با سطح اطمینان.
- ⛓️ **تشخیص زنجیره:** شناسایی بیت `option_blake2b` (`512`/`513`) برای تفکیک نودهای زنجیره **BLAKE2b / XBT** از **Bitcoin (SHA-256)**.
- 🤝 **بررسی هم‌زمان گراف و Peer محلی:** نمایش هم‌زمان وضعیت اتصال و تعداد کانال‌های مشترک شما با نود (کارآمد حتی برای Peerهای خصوصی و ثبت‌نشده در گراف).
- 🌐 **اسکن گروهی و سنجش تنوع کلاینت‌ها:** بررسی یکجای تمام کانال‌ها (`--channels`) یا Peerها (`--peers`) و گزارش آمار تنوع کلاینت، پشتیبانی از **Splicing** و آمادگی **BOLT 12**.

---

## پیش‌نیازها

| پیش‌نیاز | توضیحات |
| :--- | :--- |
| **Bash** | نسخه `4.0` به بالا (پیش‌فرض در اوبونتو و دبیان) |
| **jq** | نصب در اوبونتو: `sudo apt install jq` |
| **Core Lightning** | دسترسی فعال به دستور `lightning-cli` |

---

## نصب

مخزن را کلون کنید و دسترسی اجرا به اسکریپت بدهید:

```bash
git clone [https://github.com/PersianLightning/cln-peer-inspect.git](https://github.com/PersianLightning/cln-peer-inspect.git)
cd cln-peer-inspect
chmod +x check-node.sh
```

**اختیاری — نصب سراسری** برای اجرا از هر مسیری با دستور `check-node`:

```bash
sudo ln -s "$PWD/check-node.sh" /usr/local/bin/check-node
```

---

## سوییچ‌ها و گزینه‌ها

| سوییچ / ورودی | عملکرد |
| :--- | :--- |
| `<NODE_PUBKEY>` | بررسی یک نود تکی (اطلاعات گراف + وضعیت Peer و کانال مشترک) |
| `-v`, `--verbose` | **حالت تکی:** نمایش نام خوانای تک‌تک بیت‌های فعال<br>**حالت گروهی:** نمایش Pubkey و لیست بیت‌ها زیر هر نود |
| `-c`, `--channels` | اسکن گروهی تمام نودهایی که با آن‌ها کانال دارید |
| `-p`, `--peers` | اسکن گروهی تمام Peerهای موجود در لیست محلی نود |
| `--cli "<cmd>"` | تعیین دستور سفارشی `lightning-cli` (مناسب Docker، `sudo` یا مسیر دیتای سفارشی) |
| `-h`, `--help` | نمایش راهنمای دستور |

---

## مثال‌های اجرا

```bash
# بررسی یک نود تکی با کلید عمومی
./check-node.sh <NODE_PUBKEY>

# بررسی نود همراه با رمزگشایی نام تمام بیت‌های فعال
./check-node.sh -v <NODE_PUBKEY>

# اسکن گروهی تمام کانال‌ها و مشاهده آمار تنوع کلاینت‌ها
./check-node.sh --channels

# اسکن تمام Peerهای محلی همراه با جزئیات Pubkey و بیت‌ها
./check-node.sh --peers -v

# اجرا با مسیر دیتای سفارشی CLN
./check-node.sh --cli "lightning-cli --lightning-dir=/mnt/hdd/cln" --channels
```

---

## شفافیت و محدودیت‌ها

> تشخیص نوع کلاینت در این ابزار به‌صورت **احتمالی (Heuristic)** و بر پایه Feature Bitهای اعلام‌شده، رنگ پیش‌فرض نود (مثل `#3399ff` در LND یا ۶ کاراکتر اول Pubkey در CLN) و مقدار پیش‌فرض `cltv_expiry_delta` انجام می‌شود. تنظیمات دستی، فورک‌های آزمایشی یا تغییر رنگ و پارامترها توسط مالک نود می‌تواند بر دقت درصد نهایی اثر بگذارد.

---

## لایسنس

این پروژه تحت لایسنس [MIT](LICENSE) منتشر شده است. نگهداری و توسعه توسط **PersianLightning**.
