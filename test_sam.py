import urllib.request
import os

print("Downloading MobileSAM weights...")
url = "https://github.com/ChaoningZhang/MobileSAM/raw/master/weights/mobile_sam.pt"
urllib.request.urlretrieve(url, "mobile_sam_weights.pt")
print("Downloaded.")
