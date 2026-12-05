import re
import uuid
import os
import shutil

# Move models
src_dir = "/Users/mengwu/.gemini/tmp/mengwu/find-my-things/EdgeTAM/coreml_models"
dst_dir = "/Users/mengwu/.gemini/tmp/mengwu/find-my-things/FindMyThings/Resources"
models = ["edgetam_image_encoder.mlpackage", "edgetam_prompt_encoder.mlpackage", "edgetam_mask_decoder.mlpackage"]

for model in models:
    shutil.move(os.path.join(src_dir, model), os.path.join(dst_dir, model))

with open('/Users/mengwu/.gemini/tmp/mengwu/find-my-things/FindMyThings.xcodeproj/project.pbxproj', 'r') as f:
    content = f.read()

# Generate UUIDs
uuids = {model: (uuid.uuid4().hex[:24].upper(), uuid.uuid4().hex[:24].upper()) for model in models}

# Remove old MobileSAM
content = re.sub(r'\t\t[A-Z0-9]+ /\* MobileSAM_Encoder\.mlpackage.*?\n', '', content)

for model, (build_id, file_id) in uuids.items():
    build_str = f"\t\t{build_id} /* {model} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_id} /* {model} */; }};\n"
    content = re.sub(r'(/\* Begin PBXBuildFile section \*/\n)', r'\g<1>' + build_str, content)

    file_str = f"\t\t{file_id} /* {model} */ = {{isa = PBXFileReference; lastKnownFileType = folder.mlpackage; path = {model}; sourceTree = \"<group>\"; }};\n"
    content = re.sub(r'(/\* Begin PBXFileReference section \*/\n)', r'\g<1>' + file_str, content)

    content = re.sub(r'(/\* Resources \*/ = \{\n\s+isa = PBXGroup;\n\s+children = \(\n)', r'\g<1>\t\t\t\t' + f"{file_id} /* {model} */,\n", content)
    content = re.sub(r'(/\* Begin PBXSourcesBuildPhase section \*/\n\s+[A-Z0-9]+ /\* Sources \*/ = \{\n\s+isa = PBXSourcesBuildPhase;\n\s+buildActionMask = [0-9]+;\n\s+files = \(\n)', r'\g<1>\t\t\t\t' + f"{build_id} /* {model} in Sources */,\n", content)

with open('/Users/mengwu/.gemini/tmp/mengwu/find-my-things/FindMyThings.xcodeproj/project.pbxproj', 'w') as f:
    f.write(content)

print("Injected EdgeTAM into project.pbxproj")
