# Runtime components

Lazycord uses dynamically linked Qt and Qt WebEngine, which embeds Chromium.
The application source is MIT licensed; this does not replace the licenses of
bundled components. Any license files supplied with the selected Qt SDK are
copied into the package's licenses directory.

Qt: https://www.qt.io/licensing/open-source-lgpl-obligations
Qt WebEngine and its third-party notices:
https://doc.qt.io/qt-6.11/qtwebengine-licensing.html

The exact Qt version, source archive URL, and target architecture are recorded
in BUILD-INFO.json beside this file. Qt's source archive includes the individual
module license files and Chromium's third-party notices. Qt libraries remain
dynamic so they can be replaced with compatible builds. Qt source is available
at https://download.qt.io/archive/qt/ .

Windows packages also contain Microsoft's app-local Visual C++ runtime DLLs
from the Visual Studio 2022 redistributable directory, under Microsoft's
runtime distribution terms:
https://learn.microsoft.com/en-us/visualstudio/releases/2022/redistribution

These packages are development builds. macOS bundles are ad-hoc signed, not
Developer ID signed or notarized; Windows binaries are not Authenticode signed.
