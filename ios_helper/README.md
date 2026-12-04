# GameSaveHideHelper.dylib（悬浮球隐藏辅助插件）

配合 `游戏存档工具_2.0.dylib` 使用的轻量配套插件，无需修改原动态库二进制。

## 功能

1. **弹窗顶部加「隐藏」按钮**：点悬浮球打开「游戏存档工具」弹窗后，顶部导航栏自动多出一个「隐藏」按钮（不覆盖原有关闭按钮）。
2. **三指双击呼出 / 隐藏**：在游戏任意界面**三指双击屏幕**即可切换显示或隐藏悬浮球（手势设为 `cancelsTouchesInView = NO` 且允许并发识别，不干扰正常双指操作）。
3. **重启记忆状态**：隐藏状态写入 `NSUserDefaults`，重启游戏后仍保持界面清爽；隐藏时会弹出 1.8 秒顶部提示提醒「三指双击屏幕重新呼出」。

## 编译方式

### 方式 A：GitHub Actions 免费云编译（无需 Mac）

1. 将本仓库推送到你的 GitHub 仓库（`.github/workflows/build-ios-dylib.yml` 已配置好）。
2. 打开 GitHub 仓库 → 顶部 **Actions** → 左侧选 **Build iOS GameSaveHideHelper dylib** → 点 **Run workflow**（首次 push 改动 `ios_helper/` 也会自动触发）。
3. 约 1 分钟跑完后，在任务页面底部 **Artifacts** 下载 `GameSaveHideHelper-dylib`，解压得到 `GameSaveHideHelper.dylib`。

### 方式 B：在 Mac 本机编译

```bash
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
clang -arch arm64 -isysroot "$SDK" -miphoneos-version-min=13.0 \
  -fobjc-arc -O2 -dynamiclib \
  -install_name "@executable_path/Frameworks/GameSaveHideHelper.dylib" \
  -framework UIKit -framework Foundation \
  ios_helper/GameSaveHideHelper.m \
  -o GameSaveHideHelper.dylib
codesign --force --sign - GameSaveHideHelper.dylib
```

## 侧载使用方法

使用轻松签 / 全能签 / Sideloadly / 爱思等工具给元气骑士 IPA 注入动态库时，**同时注入两个文件**：

1. `游戏存档工具_2.0.dylib`
2. `GameSaveHideHelper.dylib`

重新签名安装即可生效。
