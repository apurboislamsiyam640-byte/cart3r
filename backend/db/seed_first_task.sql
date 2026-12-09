-- CART3R প্রথম টাস্ক (Admin-এর দেওয়া Google Sheet: C4685.xlsx)
-- চালানোর উপায়: সার্ভার সেটআপের পর  psql "$DATABASE_URL" -f db/seed_first_task.sql
-- Reward: ডিফল্ট ৳১০ (1000 paisa) — Admin Panel থেকে বদলানো যাবে।

INSERT INTO tasks (
  title, description, category, google_sheets_url,
  instructions, submission_instructions, reward_paisa, status
) VALUES (
  'ডাটা এন্ট্রি টাস্ক — C4685',
  'Google Sheet-এ দেওয়া নমুনা তথ্য এন্ট্রি করার কাজ।',
  'data_entry',
  'https://docs.google.com/spreadsheets/d/1aJCUyA43htnujpTCxRlp83wh6QD5wZzv/edit?usp=drivesdk&ouid=109403370521043535414&rtpof=true&sd=true',
  'Start Task চাপলে Google Sheet খুলবে। Sheet-এর ওপরে দেওয়া source লিংক থেকে তথ্য নিয়ে সিরিয়াল (No) ৪০ নম্বর পর্যন্ত সব সারিতে Name, Birth Day, Address, Phone Number কলামগুলো সঠিকভাবে এন্ট্রি করুন। ৪০ নম্বর পর্যন্ত পূরণ না করলে কাজ সম্পূর্ণ ধরা হবে না। ভুল তথ্য দেবেন না। কাজ শেষ হলে অ্যাপে ফিরে Submit Task চাপুন। শুধু Submit করলেই ব্যালেন্স যোগ হবে না — Admin যাচাই করে Approve করলেই Reward আপনার Wallet-এ যোগ হবে।',
  'কাজ শেষ করে Submit করুন। Admin Sheet যাচাই করে Approve করলে Reward আপনার Wallet-এ যোগ হবে।',
  1000,
  'published'
);
