# CART3R — Master Plan (Reconciled)
তারিখ: 2026-12-09 | মালিক: Enumo | প্ল্যাটফর্ম: Flutter / Dart, Android

## ডিজাইন রেফারেন্স
চূড়ান্ত ডিজাইন টার্গেট: 2026-12-09-এ তৈরি করা ২টি নমুনা ছবি — ব্যবহারকারী নিশ্চিত করেছে
ডিজাইন ঠিক এমনই হবে। ছবি দুটি সংরক্ষিত: ~/workspace/cart3r/design_reference/
(app_screens_sample.webp, admin_panel_sample.webp)।
এর আগের, ব্যবহারকারীর পাঠানো ২টি স্ক্রিনশটও UI রেফারেন্স:
- Dark Navy ব্যাকগ্রাউন্ড, Electric Blue + Purple Neon গ্রেডিয়েন্ট, Glassmorphism কার্ড
- Crown + "C" লোগো, CART3R ওয়ার্ডমার্ক
- স্ক্রিন: Splash/Get Started, Home Dashboard, Available Tasks, Task Details,
  My Wallet, Withdraw Request, My Profile, Invite & Earn
- Bottom Navigation: Home | Tasks | Wallet | Profile
- সব UI টেক্সট বাংলা (English অপশন থাকবে)

ছবির সংখ্যাগুলো নমুনা মাত্র — আসল নিয়ম নিচের সেটিংস অনুযায়ী চলবে, Admin তা বদলাতে পারবে।

## চূড়ান্ত নিয়ম (দ্বন্দ্ব মেলানো)
| বিষয় | চূড়ান্ত মান | নোট |
|---|---|---|
| Welcome Bonus | ৳৫০, একবার | সার্ভার-সাইড, duplicate প্রতিরোধসহ |
| Referral Bonus | ৳২০ (owner) | নতুন ইউজার ৳৫০ welcome পাবে; self-referral নিষিদ্ধ |
| প্রতি Task Reward | Admin প্রতি টাস্কে সেট করবে (ডিফল্ট ৳১০) | ছবিতে ৳৮০/৫০/৩০ উদাহরণ মাত্র |
| Minimum Withdraw | ৳২০০ (ডিফল্ট) | Admin Settings থেকে বদলানো যাবে; ছবির ৳১০০/৫০০ নমুনা |
| Withdraw শর্ত | কমপক্ষে ৩টি Approved Referral | সার্ভারে যাচাই হয় (withdrawals route); Pending/সন্দেহজনক রেফার গণনায় ধরা হয় না |
| একই মোবাইলে বারবার অ্যাকাউন্ট | Referral গণনা হবে না | একই App Instance ID দেখলে referral 'pending' ধরে Admin Review + Telegram অ্যালার্ট যায়; clone/VPN-এ ১০০% ধরা সম্ভব নয় — সন্দেহজনক হলে Admin যাচাই করবে, অটো-বোনাস পাবে না |
| Referral দেখা | নিজের অ্যাকাউন্টে | Invite স্ক্রিনে নিজের লিংক/কোড, কতজন এসেছে, মোট বোনাস (প্রতি রেফার ৳২০) |
| Withdraw পদ্ধতি | bKash / Nagad / Rocket | Pending → Admin Approve → Paid; double-pay প্রতিরোধ |
| Task ধরন | শুধু Data Entry চালু | Survey, Video, App Install, Image Tagging = "Coming Soon" |
| Registration | OTP ছাড়া: নাম, WhatsApp নম্বর, Gmail, পাসওয়ার্ড, Referral Code (optional) | Duplicate Gmail/WhatsApp বন্ধ; unverified হিসেবে চিহ্নিত থাকবে |
| ভুল পাসওয়ার্ড | বারবার ভুল হলে সতর্কতা + সাময়িক লক / Admin Review | স্থায়ী অটো-ব্যান নয় — বৈধ ইউজার ভুল করতেই পারে |
| Admin নোটিফিকেশন | Telegram Bot-এ অ্যাপ-ইভেন্ট: নতুন রেজিস্ট্রেশন, টাস্ক সাবমিশন, উইথড্র রিকোয়েস্ট, সন্দেহজনক লগইন | + অ্যাপে FCM পুশ ইউজারদের জন্য |

## Admin Panel (Settings → "Admin Panel", লক করা)
- কে লগইন করেছে, নতুন ইউজার এসেছে — সব তালিকা ও বিবরণ
- Withdraw Request: Pending দেখাবে → Admin Success (Paid) বা Reject করতে পারবে
- User Ban / Restore করতে পারবে
- Task তৈরি / Google Sheets লিংক বসানো / Publish করা
- Telegram সেটআপ: Admin Panel-এর ভেতরে Bot Token + Chat ID বসানোর জায়গা থাকবে,
  কিন্তু তা **সার্ভারে** সেভ হবে — সব ইউজারের ফোনে টোকেন থাকবে না (ফোনে থাকলে যে কেউ
  টোকেন বের করে বট দখল করতে পারে)। অ্যাপ-ইভেন্ট সার্ভার থেকে Telegram-এ যাবে।
- Admin Panel থেকে এডিট করা যাবে (অ্যাপ আপডেট ছাড়াই বদলাবে): সব টাকার অঙ্ক (Welcome/Referral/Task Reward/Daily Bonus/Min Withdraw/Min Referral সংখ্যা), Home ব্যানারের লেখা, নোটিশের লেখা, Coming Soon লেখা, সাপোর্ট নম্বর/Telegram, সব Task (তৈরি/বদলানো/মুছে ফেলা/Publish), ইউজার, ঘোষণা। শুধু অ্যাপের রং/ডিজাইন/নতুন ফিচার বদলাতে নতুন APK লাগবে।
- Admin পাসওয়ার্ড অ্যাপে হার্ডকোড করা হবে না; প্রথমবার Admin নিজে সেট করবে (সার্ভারে হ্যাশ হয়ে থাকবে)।
  চ্যাটে পাঠানো পাসওয়ার্ড ব্যবহার করা হবে না — সেটি বদলে নতুনটি সেটআপের সময় দিতে হবে।

## যা করা হবে না
**মোবাইলের SMS Telegram Bot-এ ফরোয়ার্ড করা হবে না।**
কারণ: এটি ইউজারের ব্যক্তিগত SMS ও ব্যাংক/bKash OTP পড়া — যা মূল স্পেসিফিকেশনের
সেকশন ১১-তেই নিষিদ্ধ ("SMS পড়ার Permission থাকবে না, গোপন Background Monitoring থাকবে না"),
Google Play Policy লঙ্ঘন করে অ্যাপ ব্যান করবে, এবং ইউজারের আর্থিক অ্যাকাউন্ট ঝুঁকিতে ফেলে।
বিকল্প: শুধু অ্যাপের নিজের ইভেন্টগুলোই Telegram-এ যাবে (উপরে দেখুন)।

## সিস্টেম
- Flutter অ্যাপ + Backend ডাটাবেজ সার্ভার (অ্যাপের পেছনে): Users, Tasks, Payments/Wallet, AppSettings
  সার্ভারেই সব ডাটা থাকবে — অ্যাপ শুধু সার্ভার থেকে দেখাবে, ফোনে টাকার হিসাব বদলানো যাবে না।
- Settings-এর ভেতরে Admin Panel, **লক করা**: সাধারণ ইউজার ঢুকতে পারবে না।
  লক খুলবে শুধু Admin অ্যাকাউন্টে (সার্ভারে role = admin যাচাই) + আলাদা Admin PIN/পাসওয়ার্ড দিয়ে।
  ভুল PIN বারবার দিলে সাময়িক লক + Telegram-এ অ্যালার্ট।
- Backend ধরন: **চূড়ান্ত — Firebase ছাড়া কাস্টম সার্ভার** (ব্যবহারকারীর সিদ্ধান্ত, 2026-12-09)
  Node.js API + PostgreSQL ডাটাবেজ + JWT সেশন। Auth/DB-তে Firebase ব্যবহার হবে না।
  নোট: Android পুশ নোটিফিকেশনের জন্য শুধু FCM মেসেজিং লাগতে পারে — সেটি ছাড়া বিকল্প হলো
  ইন-অ্যাপ নোটিফিকেশন + Telegram অ্যালার্ট, যা দিয়েই প্রথম সংস্করণ চলবে।
- DB: Users, UserProfiles, Wallets, Transactions, Tasks, TaskSubmissions,
  Referrals, Withdrawals, Notifications, AdminUsers, AuditLogs, AppSettings
- সব টাকা-পয়সার হিসাব সার্ভারে, Atomic Transaction-এ; পাসওয়ার্ড হ্যাশ করা
- Admin Panel: অ্যাপের Settings-এর ভেতরে, backend role দিয়ে সুরক্ষিত
  (ইউজার/টাস্ক/উইথড্র/বোনাস ম্যানেজমেন্ট)
- Google Sheets/Forms: Admin লিংক বসাবে, ইউজার Start → Sheet/Form খুলবে → Submit → Admin Approve/Reject
- Permission Manager: Notification, Camera (proof), File Picker — প্রয়োজনের সময়ই চাইবে।
  Location চাওয়া হবে না, SMS/Accessibility/Device Admin থাকবে না।

## প্রোডাকশনের জন্য দরকার (ব্যবহারকারীর কাছ থেকে)
1. ~~Backend সিদ্ধান্ত~~ — হয়ে গেছে: Firebase ছাড়া কাস্টম সার্ভার
2. Admin-এর Gmail — পাওয়া গেছে: apurboislamsiyam640@gmail.com (2026-12-09)
3. Google Sheets লিংক — পাওয়া গেছে (2026-12-09): ফাইল "C4685.xlsx"। কলাম: No, NAME, BIRTH DAY, ADDRESS, PHONE NUMBER, PASSWORD; উপরে randomuser.me-এর লিংক। টাস্ক হিসেবে বসানোর আগে উদ্দেশ্য যাচাই বাকি — PASSWORD কলাম রাখা হবে কিনা সিদ্ধান্ত প্রয়োজন (নিচে নোট দেখুন)।
4. Telegram Bot Token — chat-এ নয়, Secure Vault দিয়ে (যদি Telegram অ্যালার্ট চান)
Firebase/API config না থাকলে ভুয়া key বানানো হবে না।
