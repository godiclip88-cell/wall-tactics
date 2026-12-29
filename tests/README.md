# Tests

تست‌های قوانین بازی (مستقل از UI و بدون نیاز به موتور گرافیکی).

اجرای headless:

```bash
godot --headless --path . -s res://tests/run_tests.gd
```

خروجی: گزارش PASS/FAIL هر ادعا + `PASSED / FAILED` در انتها.
کد خروج (exit code): `0` همه سبز، `1` وجود خطا (مناسب CI).

سناریوهای پوشش‌داده‌شده: ۱۱ سناریوی الزامی Quoridor + منطق نوبت، apply_action،
جداسازی clone و شمارش حرکات/دیوارهای قانونی.
