# Find My Things

Find My Things is an iOS app for recording and finding personal items using the camera. This repository captures the project from the Mac backup.

## iOS app

Open `FindMyThings.xcodeproj` in Xcode on macOS. The deployment target is iOS 17. Select your signing team for a physical device. The app's Core ML packages are in `FindMyThings/Resources`.

## Python services

- For image descriptions, install `florence_requirements.txt` and run `python florence_server.py` from the repository root. Configure the server URL from the app's scan interface when running on another device.
- For the live search detector, install `fastapi`, `uvicorn`, `python-multipart`, `ultralytics`, `pillow`, and `numpy`, then run `python main.py` from `backend/`. The detector attempts to obtain model weights through Ultralytics. For a physical device, update the detector URL in `FindMyThings/Views/LiveSearchView.swift` to the reachable server address. The backend smoke scripts expect local image fixtures.
- Both services default to port 8000. Use separate ports and update the corresponding client URLs if running both on the same machine.

`EdgeSAM/` and `EdgeTAM/` preserve the checked-out model tooling with their upstream licenses. Their standalone training checkpoints can be obtained separately, as described in those projects' documentation.
