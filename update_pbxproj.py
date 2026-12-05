import re
import uuid
import sys

with open('FindMyThings.xcodeproj/project.pbxproj', 'r') as f:
    content = f.read()

# 1. Add BuildFile for Sources
build_file_uuid = uuid.uuid4().hex[:24].upper()
file_ref_uuid = uuid.uuid4().hex[:24].upper()

build_file_str = f"\t\t{build_file_uuid} /* MobileSAM_Encoder.mlpackage in Sources */ = {{isa = PBXBuildFile; fileRef = {file_ref_uuid} /* MobileSAM_Encoder.mlpackage */; }};\n"
content = re.sub(r'(/\* Begin PBXBuildFile section \*/\n)', r'\g<1>' + build_file_str, content)

# 2. Add FileReference
file_ref_str = f"\t\t{file_ref_uuid} /* MobileSAM_Encoder.mlpackage */ = {{isa = PBXFileReference; lastKnownFileType = folder.mlpackage; path = MobileSAM_Encoder.mlpackage; sourceTree = \"<group>\"; }};\n"
content = re.sub(r'(/\* Begin PBXFileReference section \*/\n)', r'\g<1>' + file_ref_str, content)

# 3. Add to PBXGroup (Resources)
resources_group_pattern = r'(/\* Resources \*/ = \{\n\s+isa = PBXGroup;\n\s+children = \(\n)'
content = re.sub(resources_group_pattern, r'\g<1>\t\t\t\t' + f"{file_ref_uuid} /* MobileSAM_Encoder.mlpackage */,\n", content)

# 4. Add to PBXSourcesBuildPhase
sources_build_pattern = r'(/\* Begin PBXSourcesBuildPhase section \*/\n\s+[A-Z0-9]+ /\* Sources \*/ = \{\n\s+isa = PBXSourcesBuildPhase;\n\s+buildActionMask = [0-9]+;\n\s+files = \(\n)'
content = re.sub(sources_build_pattern, r'\g<1>\t\t\t\t' + f"{build_file_uuid} /* MobileSAM_Encoder.mlpackage in Sources */,\n", content)

with open('FindMyThings.xcodeproj/project.pbxproj', 'w') as f:
    f.write(content)

print("Injected MobileSAM into project.pbxproj")
