#!/usr/bin/env python3
"""Generate the checked-in Xcode project from the small, explicit file layout. No dependencies."""
import hashlib, json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
objects = {}
def make(kind, label, **values):
    ident = hashlib.sha1((kind + ':' + label).encode()).hexdigest()[:24].upper()
    objects[ident] = dict(isa=kind, **values)
    return ident

sources, resources = [], []
def ref(path, filetype, source='<group>'):
    return make('PBXFileReference', str(path), lastKnownFileType=filetype, path=path.name, sourceTree=source)

def group(path, source_files, resource_files):
    children = []
    for p in sorted(path.iterdir()):
        if p.is_dir():
            if p.name in ['Instruments', 'Scores']:
                f = ref(p.relative_to(root), 'folder')
                resource_files.append(make('PBXBuildFile', str(p.relative_to(root)), fileRef=f))
                children.append(f)
            else:
                children.append(group(p, source_files, resource_files))
        elif p.suffix in ('.swift', '.xcstrings'):
            f = ref(p.relative_to(root), 'sourcecode.swift' if p.suffix=='.swift' else 'text.json.xcstrings')
            target = source_files if p.suffix=='.swift' else resource_files
            target.append(make('PBXBuildFile', str(p.relative_to(root)), fileRef=f))
            children.append(f)
    return make('PBXGroup',str(path.relative_to(root)),children=children,path=path.name,sourceTree='<group>')

appgroup = group(root/'App', sources, resources)
ui_sources, ui_resources = [], []
ui_group = group(root/'UITests', ui_sources, ui_resources)
signing_config = ref(Path('Signing.xcconfig'), 'text.xcconfig')
product = make('PBXFileReference','Product',explicitFileType='wrapper.application',includeInIndex=0,path='BrassSimulator.app',sourceTree='BUILT_PRODUCTS_DIR')
ui_product = make(
    'PBXFileReference', 'UITestsProduct', explicitFileType='wrapper.cfbundle', includeInIndex=0,
    path='BrassSimulatorUITests.xctest', sourceTree='BUILT_PRODUCTS_DIR',
)
products = make('PBXGroup','Products',children=[product,ui_product],name='Products',sourceTree='<group>')
main = make('PBXGroup','Main',children=[appgroup,ui_group,signing_config,products],sourceTree='<group>')
package = make('XCLocalSwiftPackageReference','Core',relativePath='Core')
dependency = make('XCSwiftPackageProductDependency','BrassCore',package=package,productName='BrassCore')
framework = make('PBXBuildFile','BrassCore',productRef=dependency)
def phase(kind, files, label=None):
    return make(kind,label or kind,buildActionMask=2147483647,files=files,runOnlyForDeploymentPostprocessing=0)
phases=[phase('PBXSourcesBuildPhase',sources),phase('PBXFrameworksBuildPhase',[framework]),phase('PBXResourcesBuildPhase',resources)]
def configs(scope, common, base_configuration=None):
    ids=[]
    for mode in ('Debug','Release'):
        settings=dict(common)
        if mode=='Debug':
            settings.update(
                SWIFT_OPTIMIZATION_LEVEL='-Onone',
                SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG',
                DEBUG_INFORMATION_FORMAT='dwarf',
                ENABLE_TESTABILITY='YES',
                ONLY_ACTIVE_ARCH='YES',
            )
        else:
            settings.update(SWIFT_OPTIMIZATION_LEVEL='-O',DEBUG_INFORMATION_FORMAT='dwarf-with-dsym')
        attributes = dict(buildSettings=settings, name=mode)
        if base_configuration is not None:
            attributes['baseConfigurationReference'] = base_configuration
        ids.append(make('XCBuildConfiguration', scope+mode, **attributes))
    return make('XCConfigurationList',scope,buildConfigurations=ids,defaultConfigurationIsVisible=0,defaultConfigurationName='Release')
projconfig=configs('Project',{'SDKROOT':'iphoneos','IPHONEOS_DEPLOYMENT_TARGET':'17.0','CLANG_ENABLE_MODULES':'YES','SWIFT_VERSION':'5.0'},base_configuration=signing_config)
targetconfig=configs('Target',{
    'PRODUCT_NAME':'$(TARGET_NAME)','PRODUCT_BUNDLE_IDENTIFIER':'com.saclalis.BrassSimulator',
    'CURRENT_PROJECT_VERSION':'1','MARKETING_VERSION':'0.1.0','CODE_SIGN_STYLE':'Automatic',
    'GENERATE_INFOPLIST_FILE':'YES','INFOPLIST_KEY_UILaunchScreen_Generation':'YES',
    'INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone':'UIInterfaceOrientationPortrait',
    'INFOPLIST_KEY_LSApplicationCategoryType':'public.app-category.music',
    'TARGETED_DEVICE_FAMILY':'1','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','SWIFT_EMIT_LOC_STRINGS':'YES',
    'LD_RUNPATH_SEARCH_PATHS':['$(inherited)','@executable_path/Frameworks'],
})
target=make('PBXNativeTarget','BrassSimulator',buildConfigurationList=targetconfig,buildPhases=phases,buildRules=[],dependencies=[],name='BrassSimulator',packageProductDependencies=[dependency],productName='BrassSimulator',productReference=product,productType='com.apple.product-type.application')
project=make('PBXProject','BrassSimulator',attributes={'BuildIndependentTargetsInParallel':'YES','LastSwiftUpdateCheck':'1600','LastUpgradeCheck':'1600','TargetAttributes':{target:{'CreatedOnToolsVersion':'16.0'}}},buildConfigurationList=projconfig,compatibilityVersion='Xcode 14.0',developmentRegion='en',hasScannedForEncodings=0,knownRegions=['en','ja','Base'],mainGroup=main,packageReferences=[package],productRefGroup=products,projectDirPath='',projectRoot='',targets=[target])

ui_build_config = configs('UITests', {
    'PRODUCT_NAME': '$(TARGET_NAME)',
    'PRODUCT_BUNDLE_IDENTIFIER': 'com.saclalis.BrassSimulatorUITests',
    'GENERATE_INFOPLIST_FILE': 'YES',
    'CODE_SIGN_STYLE': 'Automatic',
    'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator',
    'TARGETED_DEVICE_FAMILY': '1',
    'TEST_TARGET_NAME': 'BrassSimulator',
})
app_proxy = make(
    'PBXContainerItemProxy', 'UITestsApp', containerPortal=project,
    proxyType=1, remoteGlobalIDString=target, remoteInfo='BrassSimulator',
)
app_dependency = make('PBXTargetDependency', 'UITestsApp', target=target, targetProxy=app_proxy)
ui_target = make(
    'PBXNativeTarget', 'BrassSimulatorUITests', buildConfigurationList=ui_build_config,
    buildPhases=[phase('PBXSourcesBuildPhase', ui_sources, 'UITestsSources')],
    buildRules=[], dependencies=[app_dependency], name='BrassSimulatorUITests',
    productName='BrassSimulatorUITests', productReference=ui_product,
    productType='com.apple.product-type.bundle.ui-testing',
)
objects[project]['targets'].append(ui_target)
objects[project]['attributes']['TargetAttributes'][ui_target] = {
    'CreatedOnToolsVersion': '16.0',
    'TestTargetID': target,
}

def serialize(val, indent=0):
    pad='\t'*indent
    if isinstance(val,dict):
        return '{\n'+''.join(pad+'\t'+str(k)+' = '+serialize(v,indent+1)+';\n' for k,v in val.items())+pad+'}'
    if isinstance(val,list):
        return '(\n'+''.join(pad+'\t'+serialize(v,indent+1)+',\n' for v in val)+pad+')'
    if isinstance(val,int): return str(val)
    return json.dumps(str(val),ensure_ascii=False)
data=dict(archiveVersion=1,classes={},objectVersion=56,objects=objects,rootObject=project)
proj=root/'BrassSimulator.xcodeproj'
proj.mkdir(exist_ok=True)
(proj/'project.pbxproj').write_text('// !$*UTF8*$!\n'+serialize(data)+'\n')
scheme=proj/'xcshareddata'/'xcschemes'/'BrassSimulator.xcscheme'
scheme.parent.mkdir(parents=True,exist_ok=True)
buildref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="BrassSimulator.app" BlueprintName="BrassSimulator" ReferencedContainer="container:BrassSimulator.xcodeproj"/>'
testref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ui_target}" BuildableName="BrassSimulatorUITests.xctest" BlueprintName="BrassSimulatorUITests" ReferencedContainer="container:BrassSimulator.xcodeproj"/>'
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{buildref}</BuildActionEntry></BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
    <Testables>
      <TestableReference skipped="NO" parallelizable="NO">{testref}</TestableReference>
    </Testables>
  </TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{buildref}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
assert len(sources)==len(list((root/'App').rglob('*.swift')))
assert len(resources)==3
assert len(ui_sources)==len(list((root/'UITests').rglob('*.swift'))) and ui_sources
assert not ui_resources
print(f'Generated Xcode project: {len(sources)} app sources, {len(ui_sources)} UI test sources, {len(resources)} resource entries, {len(objects)} objects')
