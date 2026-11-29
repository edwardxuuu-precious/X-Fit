#!/usr/bin/env python3
import json,runpy,shutil,sys
from pathlib import Path
sys.dont_write_bytecode=True
ROOT=Path('/Users/edward/Documents/Fitness App')
HERE=Path(__file__).resolve().parent
if len(sys.argv)!=2:raise SystemExit('Usage: prepare-validation.py NEW_EMPTY_NON_DOCUMENTS_DIRECTORY')
target=Path(sys.argv[1]).expanduser().resolve()
assert target.is_absolute() and not target.exists() and not target.is_relative_to(Path('/Users/edward/Documents')),'Use a new directory outside Documents and the live project.'
model=runpy.run_path(str(HERE/'project_inputs.py'),run_name='model_library')
for name in model['INPUTS']:
 source=ROOT/name;destination=target/name;destination.parent.mkdir(parents=True,exist_ok=True)
 if source.is_dir():shutil.copytree(source,destination,symlinks=True)
 else:shutil.copy2(source,destination)
assert model['all_files'](target)==model['all_files'](ROOT)
assert model['project_model'](target)==model['project_model'](ROOT)
for name in ('outputs','artifacts'):(target/name).symlink_to(ROOT/name,target_is_directory=True)
print(json.dumps({'validationRoot':str(target),'sourceConfigResourceEquality':'PASS','targetModelEquality':'PASS','realFixtures':'symlinks to retained original locations','productOrPhoneWrites':0},ensure_ascii=False,indent=2))
