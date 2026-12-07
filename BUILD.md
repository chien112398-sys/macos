# ChapGate — LicenseFlow gate cho Chap To Pro (kgvn)

Dylib ObjC (arm64, iOS 13+) chèn overlay nhập key, xác thực qua LicenseFlow SDK:
`init -> activate -> check` (RSA-256 canonical + public key server), heartbeat 30s,
revoke/heartbeat fail -> khoá lại overlay.

## Build
GitHub Actions: tab Actions -> "Build ChapGate dylib and IPA" -> Run workflow.
Artifact: `ChapGate.dylib` (+ optional IPA nếu truyền `ipa_url`).

## Inject
```
python3 tools/inject_dylib.py in.ipa out.ipa ChapGate.dylib
```
Sau đó ký lại bằng eSign (ký cả nested Frameworks/ChapGate.dylib).

## Cấu hình
`src/ChapGate.m`: kServerUrl / kAppId / kVersion / kPublicKeyPem.
Key lưu NSUserDefaults `chapgate.license.key` sau khi xác thực thành công.
