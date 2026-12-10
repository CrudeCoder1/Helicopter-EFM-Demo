"""Regenerate the checked-in Visual Studio solution from its small project map."""
from pathlib import Path
import uuid
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parents[1]
TYPE = '{BC8A1FFA-BEE3-4634-8014-F334798102B3}'
PROJECTS = {
    'AH6L': ('Source/FlightModel/AH6L.vcxproj', 'DynamicLibrary',
             [p.relative_to(ROOT).as_posix() for p in sorted((ROOT/'Source/FlightModel').rglob('*.cpp'))], []),
    'MathTests': ('tests/MathTests.vcxproj', 'Application',
                  ['tests/math_tests.cpp', 'tests/governor_tests.cpp', 'tests/governor_engine_tests.cpp',
                    'tests/abuse_tests.cpp', 'tests/damage_state_tests.cpp',
                    'tests/damage_integration_tests.cpp', 'tests/impact_state_tests.cpp',
                    'tests/ground_contact_observer_tests.cpp'], []),
    'Module': ('Build/Module.vcxproj', 'Utility', [], ['AH6L', 'MathTests']),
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
        elif name == 'MathTests':
            xml += ['<ItemDefinitionGroup><ClCompile><AdditionalIncludeDirectories>$(RepoRoot)Source;$(RepoRoot)Source\\FlightModel;$(RepoRoot)Source\\FlightModel\\include;%(AdditionalIncludeDirectories)</AdditionalIncludeDirectories></ClCompile><Link><SubSystem>Console</SubSystem></Link></ItemDefinitionGroup>']
        if sources:
            xml += ['<ItemGroup>'+''.join('<ClCompile Include="'+relative(p, folder)+'" />' for p in sources)+'</ItemGroup>']
        if dependencies:
            xml += ['<ItemGroup>'+''.join('<ProjectReference Include="'+relative(PROJECTS[dep][0], folder)+'"><Project>'+guid(dep)+'</Project><ReferenceOutputAssembly>false</ReferenceOutputAssembly><LinkLibraryDependencies>false</LinkLibraryDependencies></ProjectReference>' for dep in dependencies)+'</ItemGroup>']
        xml += ['<Import Project="$(VCTargetsPath)\\Microsoft.Cpp.targets" />']
        if name == 'MathTests':
            xml += ['<Target Name="RunMathTests" AfterTargets="Build"><Exec Command="&quot;$(TargetPath)&quot;" /></Target>']
        elif name == 'Module':
            command = '$(PythonCommand) -B "$(RepoRoot)Build\\assemble.py" --binaries "$(OutDir)." --native-bundle "$(NativeBundle)" --native-bundle-sha256 "$(NativeBundleSHA256)" --configuration "$(Configuration)" --output "$(AH6LBuildRoot)stage\\$(Configuration)"'
            xml += ['<Target Name="AssembleModule" AfterTargets="Build"><Error Condition="\'$(NativeBundle)\'==\'\' Or \'$(NativeBundleSHA256)\'==\'\'" Text="Select NativeBundle and NativeBundleSHA256 explicitly; build AH6L/MathTests alone without a bundle." /><Exec Command="'+escape(command, {'"': '&quot;'})+'" /></Target>']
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
