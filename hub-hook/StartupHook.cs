using System;
using System.Reflection;
using HarmonyLib;

public static class StartupHook
{
    private static bool patched;

    public static void Initialize()
    {
        AppDomain.CurrentDomain.AssemblyLoad += (_, e) => TryPatch(e.LoadedAssembly);
        foreach (var asm in AppDomain.CurrentDomain.GetAssemblies()) TryPatch(asm);
    }

    private static void TryPatch(Assembly asm)
    {
        if (patched) return;
        Type? t = null;
        try { t = asm.GetType("Avalonia.Win32PlatformOptions", false); } catch { }
        if (t == null) return;

        var ctor = t.GetConstructor(Type.EmptyTypes);
        if (ctor == null) return;

        try
        {
            var harmony = new Harmony("local.bsa.hub.software");
            var postfix = new HarmonyMethod(typeof(StartupHook).GetMethod(
                nameof(Postfix), BindingFlags.Static | BindingFlags.NonPublic));
            harmony.Patch(ctor, postfix: postfix);
            patched = true;
            Console.Error.WriteLine("[HubHook] patched Avalonia Win32PlatformOptions -> Software/RedirectionSurface");
        }
        catch (Exception ex)
        {
            Console.Error.WriteLine("[HubHook] patch failed: " + ex);
        }
    }

    private static void Postfix(object __instance)
    {
        Set(__instance, "RenderingMode", "Software");
        Set(__instance, "CompositionMode", "RedirectionSurface");
    }

    private static void Set(object instance, string propertyName, string enumName)
    {
        var t = instance.GetType();
        var p = t.GetProperty(propertyName, BindingFlags.Public | BindingFlags.Instance);
        if (p == null || !p.CanWrite) return;
        var pt = p.PropertyType;
        var et = pt.IsGenericType ? pt.GetGenericArguments()[0] : pt;
        if (!et.IsEnum) return;
        var value = Enum.Parse(et, enumName);
        var arr = Array.CreateInstance(et, 1);
        arr.SetValue(value, 0);
        p.SetValue(instance, arr);
    }
}
