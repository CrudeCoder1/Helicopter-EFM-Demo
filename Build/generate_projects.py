"""Regenerate the checked-in Visual Studio solution from its small project map."""
from pathlib import Path
import uuid
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[1]
TYPE = '{BC8A1FFA-BEE3-4634-8014-F334798102B3}'
PROJECTS = {
    'NativeSDK': ('Build/NativeSDK.vcxproj', 'Utility', [], []),
    'AH6L': ('Source/FlightModel/AH6L.vcxproj', 'DynamicLibrary',
             [p.relative_to(ROOT).as_posix() for p in sorted((ROOT/'Source/FlightModel').rglob('*.cpp'))], []),
    'AH6LTGP': ('Source/TGP/AH6LTGP.vcxproj', 'DynamicLibrary', ['Source/TGP/camera_probe.cpp'], ['NativeSDK']),
    'AH6LRadioOps': ('Source/Radio/AH6LRadioOps.vcxproj', 'DynamicLibrary', ['Source/Radio/native_ops.cpp'], ['NativeSDK']),
    'AH6LStockADF': ('Source/ADF/AH6LStockADF.vcxproj', 'DynamicLibrary', ['Source/ADF/StockReceiverBridge.cpp'], ['NativeSDK']),
    'MathTests': ('tests/MathTests.vcxproj', 'Application', ['tests/math_tests.cpp'], []),
    'Module': ('Build/Module.vcxproj', 'Utility', [], ['AH6L', 'AH6LTGP', 'AH6LRadioOps', 'AH6LStockADF', 'MathTests']),
}


def guid(name):
    return '{'+str(uuid.uuid5(uuid.NAMESPACE_URL, 'ah6l/project/'+name)).upper()+'}'


def relative(path, start):
    import os
    return os.path.relpath(ROOT/path, start).replace('/', '\\')


def main():
    for name, (path, kind, sources, dependencies) in PROJECTS.items():
        folder = (ROOT/path).parent
        configs = ''.join('<ProjectConfiguration Include="'+c+'|x64"><Configuration>'+c+'</Configuration><Platform>x64</Platform></ProjectConfiguration>' for c in ('Debug', 'Release'))
        xml = ['<?xml version="1.0" encoding="utf-8"?>', '<Project DefaultTargets="Build" xmlns="http://schemas.microsoft.com/developer/msbuild/2003">',
               '<ItemGroup Label="ProjectConfigurations">'+configs+'</ItemGroup>',
               '<PropertyGroup Label="Globals"><ProjectGuid>'+guid(name)+'</ProjectGuid><ProjectName>'+name+'</ProjectName><WindowsTargetPlatformVersion>10.0</WindowsTargetPlatformVersion></PropertyGroup>',
               '<Import Project="$(VCTargetsPath)\\Microsoft.Cpp.Default.props" />',
               '<PropertyGroup Label="Configuration"><ConfigurationType>'+kind+'</ConfigurationType><UseDebugLibraries>false</UseDebugLibraries><CharacterSet>Unicode</CharacterSet><PlatformToolset>v143</PlatformToolset><PlatformToolset Condition="Exists(\'$(VCTargetsPath)\\Platforms\\x64\\PlatformToolsets\\v145\\Toolset.props\')">v145</PlatformToolset></PropertyGroup>',
               '<Import Project="$(VCTargetsPath)\\Microsoft.Cpp.props" />',
               '<Import Project="'+relative('Build/Project.props', folder)+'" />']
        if name == 'AH6L':
            flags = 'FM_EXPORTS;AH6L_SKID_TEST_COMMANDS=1;AH6L_COMPONENT_DAMAGE_CANDIDATE=1;AH6L_DAMAGE_CAUSES_CANDIDATE=1;AH6L_SEPARATION_CANDIDATE=1;R13_ENGINE_TIME=1;R13_FRICTION=1;R13_TAIL_POWER=1;R13_FLAP=0;R13_DENSITY=1'
            xml += ['<ItemDefinitionGroup><ClCompile><AdditionalIncludeDirectories>$(ProjectDir)include;%(AdditionalIncludeDirectories)</AdditionalIncludeDirectories><PreprocessorDefinitions>'+flags+';%(PreprocessorDefinitions)</PreprocessorDefinitions></ClCompile></ItemDefinitionGroup>']
        elif name in ('AH6LRadioOps', 'AH6LStockADF'):
            xml += ['<ItemDefinitionGroup><ClCompile><RuntimeLibrary>MultiThreaded</RuntimeLibrary><FloatingPointModel>Strict</FloatingPointModel><ControlFlowGuard>Guard</ControlFlowGuard></ClCompile></ItemDefinitionGroup>']
        elif name == 'AH6LTGP':
            xml += ['<ItemDefinitionGroup><ClCompile><AdditionalIncludeDirectories>$(GeneratedDir)include;$(RepoRoot)ThirdParty\\DCS-Avionics;%(AdditionalIncludeDirectories)</AdditionalIncludeDirectories></ClCompile><Link><AdditionalDependencies>DCS/libs/lua.lib;DCS/libs/World.lib;DCS/libs/WorldGeneral.lib;%(AdditionalDependencies)</AdditionalDependencies></Link></ItemDefinitionGroup>']
        elif name == 'MathTests':
            xml += ['<ItemDefinitionGroup><ClCompile><AdditionalIncludeDirectories>$(RepoRoot)Source;%(AdditionalIncludeDirectories)</AdditionalIncludeDirectories></ClCompile><Link><SubSystem>Console</SubSystem></Link></ItemDefinitionGroup>']
        if sources:
            xml += ['<ItemGroup>'+''.join('<ClCompile Include="'+relative(p, folder)+'" />' for p in sources)+'</ItemGroup>']
        if dependencies:
            xml += ['<ItemGroup>'+''.join('<ProjectReference Include="'+relative(PROJECTS[dep][0], folder)+'"><Project>'+guid(dep)+'</Project><ReferenceOutputAssembly>false</ReferenceOutputAssembly><LinkLibraryDependencies>false</LinkLibraryDependencies></ProjectReference>' for dep in dependencies)+'</ItemGroup>']
        xml += ['<Import Project="$(VCTargetsPath)\\Microsoft.Cpp.targets" />']
        if name == 'NativeSDK':
            command = '$(PythonCommand) -B "$(RepoRoot)Build\\prepare_native.py" --dcs "$(DCSRoot)" --output "$(GeneratedDir)." --librarian "$(VCToolsInstallDir)bin\\Hostx64\\x64\\lib.exe"'
            xml += ['<Target Name="GenerateNativeSDK" BeforeTargets="Build"><Error Condition="\'$(DCSRoot)\'==\'\'" Text="Set DCS_ROOT or DCSRoot to the supported DCS installation." /><Exec Command="'+escape(command, {'"': '&quot;'})+'" /></Target>']
        elif name == 'MathTests':
            xml += ['<Target Name="RunMathTests" AfterTargets="Build"><Exec Command="&quot;$(TargetPath)&quot;" /></Target>']
        elif name == 'Module':
            command = '$(PythonCommand) -B "$(RepoRoot)Build\\assemble.py" --binaries "$(OutDir)." --output "$(AH6LBuildRoot)stage\\$(Configuration)"'
            xml += ['<Target Name="AssembleModule" AfterTargets="Build"><Exec Command="'+escape(command, {'"': '&quot;'})+'" /></Target>']
        xml += ['</Project>']
        (ROOT/path).write_text('\n'.join(xml)+'\n', encoding='utf-8')
    solution = ['Microsoft Visual Studio Solution File, Format Version 12.00', '# Visual Studio Version 17']
    for name, (path, _, _, _) in PROJECTS.items():
        solution += ['Project("'+TYPE+'") = "'+name+'", "'+path.replace('/', '\\')+'", "'+guid(name)+'"', 'EndProject']
    solution += ['Global', '\tGlobalSection(SolutionConfigurationPlatforms) = preSolution', '\t\tDebug|x64 = Debug|x64', '\t\tRelease|x64 = Release|x64', '\tEndGlobalSection', '\tGlobalSection(ProjectConfigurationPlatforms) = postSolution']
    for name in PROJECTS:
        for config in ('Debug', 'Release'):
            for key in ('ActiveCfg', 'Build.0'):
                solution.append('\t\t'+guid(name)+'.'+config+'|x64.'+key+' = '+config+'|x64')
    solution += ['\tEndGlobalSection', 'EndGlobal']
    (ROOT/'AH6L.sln').write_text('\n'.join(solution)+'\n', encoding='utf-8')


if __name__ == '__main__':
    main()
