#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
task_temp=$(mktemp -d)
trap 'rm -rf "$task_temp"' EXIT
swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Tests/DomainChecks.swift -o "$task_temp/checks"
"$task_temp/checks"
python3 - <<'PY'
import json
from pathlib import Path
translations=json.loads(Path('PushOrPull/Translations.json').read_text())
assert set(translations)=={'en','tr','ru','ar','es','it','az'}
assert all(set(values)==set(translations['en']) for values in translations.values())
source=Path('PushOrPull/Domain.swift').read_text()
import re
for key in re.findall(r'(?:id|methodKey):"([^"\n]+)"',source):
    assert all(key in values and values[key].strip() for values in translations.values()), key
print('PASS: localized exercise, ingredient, recipe and method names')
print('PASS: localization key parity for seven languages')
PY

# Compile the exact AppState implementation on macOS; HealthKit is not needed here.
python3 - "$task_temp/StateImplementation.swift" <<'PYCODE'
from pathlib import Path
import sys
source=Path('PushOrPull/Services.swift').read_text().split('@MainActor final class HealthService')[0]
source=source.replace('import HealthKit\n','').replace('import StoreKit\n','').replace('import CoreMotion\n','')
Path(sys.argv[1]).write_text(source)
PYCODE
swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Shared/WidgetShared.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" Tests/ProfileStateChecks.swift -o "$task_temp/state-checks"
"$task_temp/state-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

python3 - "$task_temp/GymModel.swift" <<'PYCODE'
from pathlib import Path
import sys
source=Path('PushOrPull/Gyms.swift').read_text().split('@MainActor final class GymFinder')[0]
Path(sys.argv[1]).write_text(source)
PYCODE
swiftc -module-cache-path "$task_temp/cache" "$task_temp/GymModel.swift" Tests/GymChecks.swift -o "$task_temp/gym-checks"
"$task_temp/gym-checks"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Tests/ProgressionChecks.swift -o "$task_temp/progression-checks"
"$task_temp/progression-checks"
python3 - <<'PYCODE'
from pathlib import Path
import json,re
translations=json.loads(Path('PushOrPull/Translations.json').read_text())
source=Path('PushOrPull/ExerciseLearning.swift').read_text()
movements=re.search(r'enum Movement.*?case (.*?)\n}',source,re.S).group(1).replace(' ','').split(',')
for movement in movements:
    assert all('tech_'+movement in strings for strings in translations.values()),movement
for key in re.findall(r'return "(variation[^"\n]+)"',source):
    assert all(key in strings for strings in translations.values()),key
print('PASS: every movement family and variant translated in seven languages')
PYCODE

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Tests/GuideChecks.swift -o "$task_temp/guide-checks"
"$task_temp/guide-checks"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift Tests/NutritionToolsChecks.swift -o "$task_temp/nutrition-checks"
"$task_temp/nutrition-checks"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift Tests/WellnessChecks.swift -o "$task_temp/wellness-checks"
"$task_temp/wellness-checks"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift Tests/MealPrepChecks.swift -o "$task_temp/prep-checks"
"$task_temp/prep-checks"
swiftc -module-cache-path "$task_temp/cache" Shared/WidgetShared.swift Tests/WidgetDataChecks.swift -o "$task_temp/widget-checks"
"$task_temp/widget-checks" "$task_temp"

python3 - "$task_temp/WatchState.swift" <<'PYCODE'
from pathlib import Path
import sys
source=Path('PushOrPull/PhoneWatchBridge.swift').read_text().split('@MainActor extension AppState')[1]
Path(sys.argv[1]).write_text('import Foundation\n@MainActor extension AppState'+source)
PYCODE
swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift Shared/WidgetShared.swift Shared/WatchShared.swift PushOrPull/ExerciseLearning.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" "$task_temp/WatchState.swift" Tests/AddedFeaturesChecks.swift -o "$task_temp/added-checks"
"$task_temp/added-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift Shared/WidgetShared.swift Shared/WatchShared.swift Tests/WatchLocalChecks.swift -o "$task_temp/watch-local-checks"
"$task_temp/watch-local-checks"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Shared/WidgetShared.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" Tests/EverydayFeaturesChecks.swift -o "$task_temp/everyday-checks"
"$task_temp/everyday-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Shared/WidgetShared.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" Tests/TrainingToolsChecks.swift -o "$task_temp/training-tools-checks"
"$task_temp/training-tools-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift Tests/StepChecks.swift -o "$task_temp/step-checks"
"$task_temp/step-checks"

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Shared/WidgetShared.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" Tests/PersonalToolsChecks.swift -o "$task_temp/personal-checks"
"$task_temp/personal-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

python3 - <<'PYCODE'
from pathlib import Path
import json,re
root=Path('PushOrPull');strings=json.loads((root/'Translations.json').read_text())
for name in ['PersonalToolsView.swift','WalkRoutesView.swift']:
    for key in re.findall(r'state\.t\("([^"\n]+)"\)',(root/name).read_text()):
        assert all(key in values and values[key].strip() for values in strings.values()),key
for name in ['Localizable.xcstrings','AppShortcuts.xcstrings']:
    catalog=json.loads((root/name).read_text())
    assert all(set(value['localizations']) == set(strings) for value in catalog['strings'].values())
    if name.startswith('AppShortcuts'):
        assert all('${applicationName}' in unit['stringUnit']['value'] for value in catalog['strings'].values() for unit in value['localizations'].values())
print('PASS: every personal-tools screen key and native Siri title/phrase localized in seven languages')
PYCODE

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Shared/WidgetShared.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" Tests/DailySupportChecks.swift -o "$task_temp/support-checks"
"$task_temp/support-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

python3 - <<'PYCODE'
from pathlib import Path
import re,json
root=Path('PushOrPull');translations=json.loads((root/'Translations.json').read_text())
for key in re.findall(r'state\.t\("([^"\n]+)"\)',(root/'DailySupportView.swift').read_text()):
    assert all(key in values and values[key].strip() for values in translations.values()),key
for key in ['difficulty_easy','difficulty_suitable','difficulty_hard','expiryPast','expirySoon','expiryLater','focusWorkout','focusMeal','focusWater','focusWalk']:
    assert all(key in values for values in translations.values()),key
for recipe in re.findall(r'Recipe\(id:"([^"\n]+)"',(root/'Domain.swift').read_text()):
    assert (root/'Assets.xcassets'/('food_'+recipe+'.imageset')).is_dir(),recipe
for exercise in re.findall(r'Exercise\(id:"([^"\n]+)"',(root/'Domain.swift').read_text()):
    assert (root/'Assets.xcassets'/('exercise_'+exercise+'.imageset')).is_dir(),exercise
print('PASS: daily-support screens/advice in seven languages and bundled offline recipe/exercise images')
PYCODE

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Shared/WidgetShared.swift PushOrPull/WidgetBridge.swift PushOrPull/BackupCodec.swift "$task_temp/StateImplementation.swift" Tests/GrowthChecks.swift -o "$task_temp/growth-checks"
"$task_temp/growth-checks" "$task_temp" "$PWD/PushOrPull/Translations.json"

python3 - <<'PYCODE'
from pathlib import Path
import re,json
root=Path('PushOrPull');translations=json.loads((root/'Translations.json').read_text())
keys=set(re.findall(r'state\.t\("([^"\n]+)"\)',(root/'GrowthView.swift').read_text()))
keys.update('guideTask'+str(day) for day in range(1,8))
keys.update('issue_'+area for area in ['home','training','nutrition','watch','other'])
keys.update(['badgeFirstWorkout','badgeTenWorkouts','badgeTwentyFive','badgeFirstMeal','badgeFirstWalk','badgePersonalBest'])
for key in keys:
    if chr(92)+"(" in key: continue
    assert all(key in values and values[key].strip() for values in translations.values()),key
print('PASS: first-week tasks, timed training, achievements, comparison and support report labels in seven languages')
PYCODE

swiftc -module-cache-path "$task_temp/cache" PushOrPull/LocalCredentials.swift Tests/LocalAuthChecks.swift -o "$task_temp/auth-checks"
"$task_temp/auth-checks"
python3 - <<'PY'
from pathlib import Path
import json,re
root=Path('PushOrPull');strings=json.loads((root/'Translations.json').read_text())
keys=set(re.findall(r'"(auth[A-Z][A-Za-z]+)"',(root/'AuthView.swift').read_text()))
keys.add('authPrivacyNote')
for key in keys:
    assert all(key in locale and locale[key].strip() for locale in strings.values()),key
print('PASS: account fields, errors, recovery, privacy and deletion copy localized in seven languages')
PY

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Tests/PlusChecks.swift -o "$task_temp/plus-checks"
"$task_temp/plus-checks"
python3 - <<'PY'
from pathlib import Path
import json,re
root=Path('PushOrPull');strings=json.loads((root/'Translations.json').read_text())
source=(root/'PushOrPullApp.swift').read_text()+(root/'GrowthView.swift').read_text()
keys=set(re.findall(r'"(plus[A-Z][A-Za-z]+)"',source))
for key in keys:
    assert all(key in locale and locale[key].strip() for locale in strings.values()),key
assert 'struct MealPrepView: View' in source and 'PlusAccess(feature:"plusPrep")' in source
routine=(root/'TrainingToolsView.swift').read_text()
assert 'PlusAccess(feature:"plusRoutines")' in routine and 'membership.entitled && state.saveRoutine' in routine
assert 'localPreview:true' not in source
print('PASS: Plus copy in seven languages, guarded prep/routine editor and removed paywall development unlock')
PY

swiftc -module-cache-path "$task_temp/cache" PushOrPull/Domain.swift PushOrPull/TrainingProgress.swift PushOrPull/ExerciseLearning.swift Tests/ActivityBadgeChecks.swift -o "$task_temp/activity-checks"
"$task_temp/activity-checks"
python3 - <<'PY'
import json
from pathlib import Path
strings=json.loads(Path('PushOrPull/Translations.json').read_text())
for key in ['activityBadge7','activityBadge30','activityBadge100','activityBadgeTitle','activityBadgeDays','activityBadgeNote','activityBadgeOpen']:
    assert all(key in values and values[key].strip() for values in strings.values()),key
print('PASS: activity badge titles, rules, counts and accessibility hint in seven languages')
PY
