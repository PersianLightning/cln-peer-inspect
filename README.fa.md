# cln-peer-inspect

[English Documentation](README.md)

ابزار سبک و کاملاً محلی به زبان Bash برای اپراتورهای **Core Lightning (CLN)** جهت بررسی نودهای شبکه لایتنینگ، رمزگشایی Feature Bitهای استاندارد **BOLT #9**، مشاهده وضعیت Peer و کانال مشترک، تشخیص زنجیره (از جمله **BLAKE2b / XBT**) و تخمین نوع پیاده‌سازی نود مقابل (**LND**، **CLN**، **Eclair**، **LDK**) بدون نیاز به اکسپلوررهای آنلاین.

## قابلیت‌ها

- **کاملاً محلی و حافظ حریم خصوصی:** تمام اطلاعات مستقیماً از نود CLN خودتان خوانده می‌شود (`listnodes`، `listpeers`، `listpeerchannels`، `listchannels`) و هیچ درخواستی به سرورهای ثالث ارسال نمی‌شود.
- **دیکدر کامل Feature Bits:** تبدیل رشته هگزادسیمال `features` (بدون محدودیت ۶۴ بیتی) به شماره بیت و نام خوانای هر قابلیت به تفکیک اجباری (`Req`) و اختیاری (`Opt`).
- **اثر انگشت‌نگاری و امتیازدهی درصدی:** تخمین نوع کلاینت نود مقابل بر اساس ترکیب بیت‌های شاخص، رنگ پیش‌فرض و `cltv_expiry_delta`.
- **تشخیص نوع زنجیره:** شناسایی بیت `option_blake2b` (`512`/`513`) برای تفکیک نودهای شبکه **BLAKE2b / XBT** از شبکه **Bitcoin (SHA-256)**.
- **بررسی هم‌زمان گراف و Peer محلی:** نمایش هم‌زمان وضعیت اتصال و تعداد کانال‌های مشترک شما با نود (کارآمد حتی برای نودهای خصوصی که در گراف عمومی نیستند).
- **اسکن گروهی کانال‌ها و Peerها:** بررسی یکجای کل کانال‌های نود شما برای سنجش تنوع کلاینت‌ها (Client Diversity)، پشتیبانی از Splicing و آمادگی BOLT 12.

## پیش‌نیازها

- **Bash** نسخه ۴ به بالا
- **jq** (نصب در اوبونتو: `sudo apt install jq`)
- **Core Lightning** (`lightning-cli`)

## نصب

```bash
git clone [https://github.com/YOUR_USERNAME/cln-peer-inspect.git](https://github.com/YOUR_USERNAME/cln-peer-inspect.git)
cd cln-peer-inspect
chmod +x check-node.sh
```

اختیاری — برای اجرا از هر مسیری با دستور `check-node`:

```bash
sudo ln -s "$PWD/check-node.sh" /usr/local/bin/check-node
```

## نحوه استفاده

```bash
# بررسی یک نود تکی با کلید عمومی
./check-node.sh <NODE_PUBKEY>

# بررسی یک نود همراه با نمایش نام خوانای تمام بیت‌های فعال
./check-node.sh -v <NODE_PUBKEY>

# اسکن گروهی تمام نودهایی که با آن‌ها کانال دارید
./check-node.sh --channels

# اسکن گروهی تمام Peerهای محلی همراه با Pubkey و لیست بیت‌ها
./check-node.sh --peers -v

# اجرای اسکریپت با دستور سفارشی lightning-cli (مثلاً Docker یا مسیر دیتای سفارشی)
./check-node.sh --cli "lightning-cli --lightning-dir=/mnt/hdd/cln" --channels

# نمایش راهنما
./check-node.sh --help
```

## نکته مهم درباره دقت تشخیص (Disclaimer)

در پروتکل لایتنینگ هیچ فیلد رسمی شبیه `User-Agent` برای اعلام نام نرم‌افزار نود وجود ندارد. بنابراین تشخیص نوع کلاینت در این ابزار به صورت **احتمالی (Heuristic)** و بر پایه Feature Bitها، رنگ پیش‌فرض و مقدار `delay` کانال‌ها انجام می‌شود. تنظیمات دستی، فورک‌های سفارشی یا تغییر رنگ و پارامترها می‌تواند روی درصد تشخیص اثر بگذارد.

## لایسنس

این پروژه تحت لایسنس [MIT](LICENSE) منتشر شده است.
