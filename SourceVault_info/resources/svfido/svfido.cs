// svfido 1.1: owner-key helper of SourceVault over the Windows WebAuthn API (webauthn.dll).
// Used by SourceVault_ownerkey.wl (design doc 13, step Y1: owner ticket signatures "webauthn-es256";
// step Y4: PRF (hmac-secret) to unwrap the at-rest group keys, 1.1).
// Struct layouts follow microsoft/webauthn webauthn.h (MIT License, Copyright (c) Microsoft Corporation).
// C# 5 (csc of .NET Framework 4.x): no string interpolation, no ?. operator. ASCII only.
//
//   svfido version
//   svfido create   <rpId> <uv> <cross|platform> <keyName> [excludeCredIdsCsv|-]   -> JSON (credential id, authData)
//   svfido signhash <rpId> <credIdsCsv> <uv> <challengeHex64> [cross|platform]     -> JSON (assertion parts)
//   svfido prfsign  <rpId> <credIdsCsv> <uv> <challengeHex64> <saltHex64> [cross|platform] -> JSON (assertion parts + PRF)
//   svfido delete   <credIdB64>          (deletes a platform = Windows Hello credential)
//
// uv = required | preferred | discouraged. credIdsCsv = base64 credential ids joined by ",".
// prfsign     signs the challenge like signhash and, in the same touch, evaluates the PRF (hmac-secret) of the answering
//             credential with the 32-byte salt (global salt: the same salt for every listed credential). "PrfHex" is the
//             first 32-byte output. It is a secret: it is written only to stdout (the pipe of the calling kernel), never to a file.
// create      makes a non-resident ES256 credential with hmac-secret enabled. Credentials in excludeCredIdsCsv
//             make the authenticator refuse when it already holds one of them (the same key cannot be enrolled twice).
// signhash    signs the given 32-byte challenge (the SHA-256 of the owner-ticket payload, computed by the caller).
//             Any of the listed credentials may answer; the JSON says which one did.
// Except for the PRF output of prfsign, the helper prints public data only (credential ids, authenticator data, signatures).
// The Windows security dialog is parented to the foreground window. Exit code: 0 OK, 1 usage, 2 WebAuthn error, 3 exception,
// 4 no PRF output (prfsign on a credential without hmac-secret).
using System;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;

static class Native
{
    [StructLayout(LayoutKind.Sequential)] public struct RpInfo { public uint dwVersion; public IntPtr pwszId; public IntPtr pwszName; public IntPtr pwszIcon; }
    [StructLayout(LayoutKind.Sequential)] public struct UserInfo { public uint dwVersion; public uint cbId; public IntPtr pbId; public IntPtr pwszName; public IntPtr pwszIcon; public IntPtr pwszDisplayName; }
    [StructLayout(LayoutKind.Sequential)] public struct ClientData { public uint dwVersion; public uint cbClientDataJSON; public IntPtr pbClientDataJSON; public IntPtr pwszHashAlgId; }
    [StructLayout(LayoutKind.Sequential)] public struct CoseParam { public uint dwVersion; public IntPtr pwszCredentialType; public int lAlg; }
    [StructLayout(LayoutKind.Sequential)] public struct CoseParams { public uint cCredentialParameters; public IntPtr pCredentialParameters; }
    [StructLayout(LayoutKind.Sequential)] public struct Credential { public uint dwVersion; public uint cbId; public IntPtr pbId; public IntPtr pwszCredentialType; }
    [StructLayout(LayoutKind.Sequential)] public struct Credentials { public uint cCredentials; public IntPtr pCredentials; }
    [StructLayout(LayoutKind.Sequential)] public struct Extension { public IntPtr pwszExtensionIdentifier; public uint cbExtension; public IntPtr pvExtension; }
    [StructLayout(LayoutKind.Sequential)] public struct Extensions { public uint cExtensions; public IntPtr pExtensions; }
    [StructLayout(LayoutKind.Sequential)] public struct HmacSalt { public uint cbFirst; public IntPtr pbFirst; public uint cbSecond; public IntPtr pbSecond; }
    [StructLayout(LayoutKind.Sequential)] public struct HmacSaltValues { public IntPtr pGlobalHmacSalt; public uint cCredWithHmacSecretSaltList; public IntPtr pCredWithHmacSecretSaltList; }

    [StructLayout(LayoutKind.Sequential)]
    public struct MakeCredOptions
    {
        public uint dwVersion; public uint dwTimeoutMilliseconds;
        public Credentials CredentialList; public Extensions Extensions;
        public uint dwAuthenticatorAttachment; public int bRequireResidentKey; public uint dwUserVerificationRequirement;
        public uint dwAttestationConveyancePreference; public uint dwFlags;
        public IntPtr pCancellationId;                                                  // v2
        public IntPtr pExcludeCredentialList;                                           // v3
        public uint dwEnterpriseAttestation; public uint dwLargeBlobSupport; public int bPreferResidentKey; // v4
        public int bBrowserInPrivateMode;                                               // v5
        public int bEnablePrf;                                                          // v6
        public IntPtr pLinkedDevice; public uint cbJsonExt; public IntPtr pbJsonExt;    // v7
        public IntPtr pPRFGlobalEval; public uint cCredentialHints; public IntPtr ppwszCredentialHints; public int bThirdPartyPayment; // v8
        public IntPtr pwszRemoteWebOrigin; public uint cbCreationOptionsJSON; public IntPtr pbCreationOptionsJSON; public uint cbAuthenticatorId; public IntPtr pbAuthenticatorId; // v9
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct GetAssertionOptions
    {
        public uint dwVersion; public uint dwTimeoutMilliseconds;
        public Credentials CredentialList; public Extensions Extensions;
        public uint dwAuthenticatorAttachment; public uint dwUserVerificationRequirement; public uint dwFlags;
        public IntPtr pwszU2fAppId; public IntPtr pbU2fAppId;                           // v2
        public IntPtr pCancellationId;                                                  // v3
        public IntPtr pAllowCredentialList;                                             // v4
        public uint dwCredLargeBlobOperation; public uint cbCredLargeBlob; public IntPtr pbCredLargeBlob; // v5
        public IntPtr pHmacSecretSaltValues; public int bBrowserInPrivateMode;          // v6
        public IntPtr pLinkedDevice; public int bAutoFill; public uint cbJsonExt; public IntPtr pbJsonExt; // v7
        public uint cCredentialHints; public IntPtr ppwszCredentialHints;               // v8
        public IntPtr pwszRemoteWebOrigin; public uint cbRequestOptionsJSON; public IntPtr pbRequestOptionsJSON; public uint cbAuthenticatorId; public IntPtr pbAuthenticatorId; // v9
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct CredentialAttestation
    {
        public uint dwVersion; public IntPtr pwszFormatType;
        public uint cbAuthenticatorData; public IntPtr pbAuthenticatorData;
        public uint cbAttestation; public IntPtr pbAttestation;
        public uint dwAttestationDecodeType; public IntPtr pvAttestationDecode;
        public uint cbAttestationObject; public IntPtr pbAttestationObject;
        public uint cbCredentialId; public IntPtr pbCredentialId;
        public Extensions Extensions;                                                   // v2
        public uint dwUsedTransport;                                                    // v3
        public int bEpAtt; public int bLargeBlobSupported; public int bResidentKey;     // v4
        public int bPrfEnabled;                                                         // v5
        public uint cbUnsignedExtensionOutputs; public IntPtr pbUnsignedExtensionOutputs; // v6
        public IntPtr pHmacSecret; public int bThirdPartyPayment;                       // v7
        public uint dwTransports; public uint cbClientDataJSON; public IntPtr pbClientDataJSON; public uint cbRegistrationResponseJSON; public IntPtr pbRegistrationResponseJSON; // v8
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct Assertion
    {
        public uint dwVersion;
        public uint cbAuthenticatorData; public IntPtr pbAuthenticatorData;
        public uint cbSignature; public IntPtr pbSignature;
        public Credential Credential;
        public uint cbUserId; public IntPtr pbUserId;
        public Extensions Extensions; public uint cbCredLargeBlob; public IntPtr pbCredLargeBlob; public uint dwCredLargeBlobStatus; // v2
        public IntPtr pHmacSecret;                                                      // v3
        public uint dwUsedTransport;                                                    // v4
        public uint cbUnsignedExtensionOutputs; public IntPtr pbUnsignedExtensionOutputs; // v5
        public uint cbClientDataJSON; public IntPtr pbClientDataJSON; public uint cbAuthenticationResponseJSON; public IntPtr pbAuthenticationResponseJSON; // v6
    }

    [DllImport("webauthn.dll")] public static extern uint WebAuthNGetApiVersionNumber();
    [DllImport("webauthn.dll")] public static extern int WebAuthNAuthenticatorMakeCredential(IntPtr hWnd, ref RpInfo rp, ref UserInfo user, ref CoseParams p, ref ClientData cd, ref MakeCredOptions opt, out IntPtr ppAttestation);
    [DllImport("webauthn.dll")] public static extern int WebAuthNAuthenticatorGetAssertion(IntPtr hWnd, [MarshalAs(UnmanagedType.LPWStr)] string rpId, ref ClientData cd, ref GetAssertionOptions opt, out IntPtr ppAssertion);
    [DllImport("webauthn.dll")] public static extern void WebAuthNFreeCredentialAttestation(IntPtr p);
    [DllImport("webauthn.dll")] public static extern void WebAuthNFreeAssertion(IntPtr p);
    [DllImport("webauthn.dll")] public static extern IntPtr WebAuthNGetErrorName(int hr);
    [DllImport("webauthn.dll")] public static extern int WebAuthNDeletePlatformCredential(uint cbCredentialId, byte[] pbCredentialId);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
}

static class Program
{
    const string HelperVersion = "1.1";
    const string TypePublicKey = "public-key";
    static readonly System.Collections.Generic.List<IntPtr> allocs = new System.Collections.Generic.List<IntPtr>();

    static IntPtr Str(string s) { var p = Marshal.StringToHGlobalUni(s); allocs.Add(p); return p; }
    static IntPtr Bytes(byte[] b) { var p = Marshal.AllocHGlobal(Math.Max(1, b.Length)); Marshal.Copy(b, 0, p, b.Length); allocs.Add(p); return p; }
    static IntPtr Struct<T>(T s) { var p = Marshal.AllocHGlobal(Marshal.SizeOf(typeof(T))); Marshal.StructureToPtr(s, p, false); allocs.Add(p); return p; }
    static byte[] Read(IntPtr p, uint n) { var b = new byte[n]; if (n > 0 && p != IntPtr.Zero) Marshal.Copy(p, b, 0, (int)n); return b; }
    static void FreeAll() { foreach (var p in allocs) Marshal.FreeHGlobal(p); allocs.Clear(); }

    static uint Uv(string s) { return s == "required" ? 1u : s == "preferred" ? 2u : 3u; }
    static bool UvOk(string s) { return s == "required" || s == "preferred" || s == "discouraged"; }
    static bool AttachOk(string s) { return s == "cross" || s == "platform"; }
    static byte[] FromHex(string h) { var b = new byte[h.Length / 2]; for (int i = 0; i < b.Length; i++) b[i] = Convert.ToByte(h.Substring(2 * i, 2), 16); return b; }
    static string B64Url(byte[] b) { return Convert.ToBase64String(b).TrimEnd('=').Replace('+', '-').Replace('/', '_'); }
    static string Esc(string s) { return s == null ? "" : s.Replace("\\", "\\\\").Replace("\"", "\\\""); }
    static IntPtr Hwnd() { var h = Native.GetForegroundWindow(); return h != IntPtr.Zero ? h : Native.GetConsoleWindow(); }
    static uint Attach(string s) { return s == "platform" ? 1u : 2u; }
    static string ErrName(int hr) { var p = Native.WebAuthNGetErrorName(hr); return p == IntPtr.Zero ? "" : Marshal.PtrToStringUni(p); }
    static string Err(int hr) { return "{\"Status\":\"Error\",\"HResult\":\"0x" + hr.ToString("X8") + "\",\"Name\":\"" + Esc(ErrName(hr)) + "\"}"; }

    // a contiguous array of WEBAUTHN_CREDENTIAL from "id1,id2,.." (base64); null / "" / "-" gives an empty list
    static Native.Credentials CredList(string csv)
    {
        var list = new Native.Credentials();
        if (string.IsNullOrEmpty(csv) || csv == "-") return list;
        var parts = csv.Split(new char[] { ',' }, StringSplitOptions.RemoveEmptyEntries);
        int size = Marshal.SizeOf(typeof(Native.Credential));
        var arr = Marshal.AllocHGlobal(Math.Max(1, size * parts.Length)); allocs.Add(arr);
        for (int i = 0; i < parts.Length; i++)
        {
            var id = Convert.FromBase64String(parts[i]);
            var c = new Native.Credential(); c.dwVersion = 1; c.cbId = (uint)id.Length; c.pbId = Bytes(id); c.pwszCredentialType = Str(TypePublicKey);
            Marshal.StructureToPtr(c, IntPtr.Add(arr, i * size), false);
        }
        list.cCredentials = (uint)parts.Length; list.pCredentials = arr;
        return list;
    }

    static Native.ClientData MakeClientData(string type, string rpId, byte[] challenge)
    {
        var json = "{\"type\":\"" + type + "\",\"challenge\":\"" + B64Url(challenge) + "\",\"origin\":\"https://" + rpId + "\",\"crossOrigin\":false}";
        var jb = Encoding.UTF8.GetBytes(json);
        var cd = new Native.ClientData(); cd.dwVersion = 1; cd.cbClientDataJSON = (uint)jb.Length; cd.pbClientDataJSON = Bytes(jb); cd.pwszHashAlgId = Str("SHA-256");
        return cd;
    }

    static int Create(string rpId, string uv, string attach, string keyName, string excludeCsv)
    {
        var rp = new Native.RpInfo(); rp.dwVersion = 1; rp.pwszId = Str(rpId); rp.pwszName = Str("SourceVault");
        var uid = new byte[16]; var challenge = new byte[32];
        using (var rng = RandomNumberGenerator.Create()) { rng.GetBytes(uid); rng.GetBytes(challenge); }
        var user = new Native.UserInfo(); user.dwVersion = 1; user.cbId = (uint)uid.Length; user.pbId = Bytes(uid);
        user.pwszName = Str("sourcevault-owner"); user.pwszDisplayName = Str("SourceVault owner (" + keyName + ")");
        var cp = new Native.CoseParam(); cp.dwVersion = 1; cp.pwszCredentialType = Str(TypePublicKey); cp.lAlg = -7; // ES256
        var cps = new Native.CoseParams(); cps.cCredentialParameters = 1; cps.pCredentialParameters = Struct(cp);
        var cd = MakeClientData("webauthn.create", rpId, challenge);
        var hmacOn = Bytes(BitConverter.GetBytes(1));
        var ext = new Native.Extension(); ext.pwszExtensionIdentifier = Str("hmac-secret"); ext.cbExtension = 4; ext.pvExtension = hmacOn;
        var opt = new Native.MakeCredOptions();
        opt.dwVersion = 6; opt.dwTimeoutMilliseconds = 120000;
        opt.CredentialList = CredList(excludeCsv);   // in MakeCredential options this list is the exclude list
        opt.Extensions.cExtensions = 1; opt.Extensions.pExtensions = Struct(ext);
        opt.dwAuthenticatorAttachment = Attach(attach); // 2 = cross-platform (security key), 1 = platform (Windows Hello)
        opt.bRequireResidentKey = attach == "platform" ? 1 : 0; opt.bPreferResidentKey = 0; // Windows Hello passkeys are discoverable
        opt.dwUserVerificationRequirement = Uv(uv);
        opt.dwAttestationConveyancePreference = 1;  // none
        opt.bEnablePrf = 1;
        IntPtr pAtt;
        int hr = Native.WebAuthNAuthenticatorMakeCredential(Hwnd(), ref rp, ref user, ref cps, ref cd, ref opt, out pAtt);
        if (hr != 0 || pAtt == IntPtr.Zero) { Console.WriteLine(Err(hr)); FreeAll(); return 2; }
        var a = (Native.CredentialAttestation)Marshal.PtrToStructure(pAtt, typeof(Native.CredentialAttestation));
        var credId = Read(a.pbCredentialId, a.cbCredentialId);
        var authData = Read(a.pbAuthenticatorData, a.cbAuthenticatorData);
        bool hmacExt = false;
        for (int i = 0; i < a.Extensions.cExtensions; i++)
        {
            var e = (Native.Extension)Marshal.PtrToStructure(IntPtr.Add(a.Extensions.pExtensions, i * Marshal.SizeOf(typeof(Native.Extension))), typeof(Native.Extension));
            if (Marshal.PtrToStringUni(e.pwszExtensionIdentifier) == "hmac-secret" && e.cbExtension >= 4) hmacExt = Marshal.ReadInt32(e.pvExtension) != 0;
        }
        Console.WriteLine("{\"Status\":\"OK\",\"Format\":\"" + Esc(Marshal.PtrToStringUni(a.pwszFormatType)) +
            "\",\"CredentialIdB64\":\"" + Convert.ToBase64String(credId) +
            "\",\"Flags\":" + authData[32] + ",\"HmacSecretExtension\":" + (hmacExt ? "true" : "false") +
            ",\"PrfEnabled\":" + (a.dwVersion >= 5 ? (a.bPrfEnabled != 0 ? "true" : "false") : "null") +
            ",\"ResidentKey\":" + (a.dwVersion >= 4 ? (a.bResidentKey != 0 ? "true" : "false") : "null") +
            ",\"UsedTransport\":" + a.dwUsedTransport + ",\"AuthDataB64\":\"" + Convert.ToBase64String(authData) + "\"}");
        Native.WebAuthNFreeCredentialAttestation(pAtt); FreeAll();
        return 0;
    }

    static int SignHash(string rpId, string credCsv, string uv, string challengeHex, string attach)
    {
        return Assert(rpId, credCsv, uv, challengeHex, null, attach);
    }

    // signhash (saltHex == null) and prfsign (saltHex = 32-byte global salt)
    static int Assert(string rpId, string credCsv, string uv, string challengeHex, string saltHex, string attach)
    {
        var challenge = FromHex(challengeHex);
        var cd = MakeClientData("webauthn.get", rpId, challenge);
        var clientJson = Read(cd.pbClientDataJSON, cd.cbClientDataJSON);
        var opt = new Native.GetAssertionOptions();
        opt.dwVersion = 6; opt.dwTimeoutMilliseconds = 120000;
        opt.CredentialList = CredList(credCsv);
        opt.dwAuthenticatorAttachment = Attach(attach);
        opt.dwUserVerificationRequirement = Uv(uv);
        if (saltHex != null)
        {
            var s1 = FromHex(saltHex);
            var salt = new Native.HmacSalt(); salt.cbFirst = (uint)s1.Length; salt.pbFirst = Bytes(s1);
            var vals = new Native.HmacSaltValues(); vals.pGlobalHmacSalt = Struct(salt);
            opt.pHmacSecretSaltValues = Struct(vals);
        }
        IntPtr pAs;
        int hr = Native.WebAuthNAuthenticatorGetAssertion(Hwnd(), rpId, ref cd, ref opt, out pAs);
        if (hr != 0 || pAs == IntPtr.Zero) { Console.WriteLine(Err(hr)); FreeAll(); return 2; }
        var a = (Native.Assertion)Marshal.PtrToStructure(pAs, typeof(Native.Assertion));
        var authData = Read(a.pbAuthenticatorData, a.cbAuthenticatorData);
        var sig = Read(a.pbSignature, a.cbSignature);
        var usedCred = Read(a.Credential.pbId, a.Credential.cbId);
        string prf = "";
        if (saltHex != null)
        {
            if (a.dwVersion < 3 || a.pHmacSecret == IntPtr.Zero)
            {
                Console.WriteLine("{\"Status\":\"NoPrf\",\"CredentialIdB64\":\"" + Convert.ToBase64String(usedCred) + "\"}");
                Native.WebAuthNFreeAssertion(pAs); FreeAll(); return 4;
            }
            var hs = (Native.HmacSalt)Marshal.PtrToStructure(a.pHmacSecret, typeof(Native.HmacSalt));
            var o1 = Read(hs.pbFirst, hs.cbFirst);
            if (o1.Length != 32)
            {
                Console.WriteLine("{\"Status\":\"NoPrf\",\"CredentialIdB64\":\"" + Convert.ToBase64String(usedCred) + "\"}");
                Native.WebAuthNFreeAssertion(pAs); FreeAll(); return 4;
            }
            var sb = new StringBuilder(); foreach (var x in o1) sb.Append(x.ToString("x2"));
            prf = ",\"PrfHex\":\"" + sb.ToString() + "\"";
            Array.Clear(o1, 0, o1.Length);
        }
        Console.WriteLine("{\"Status\":\"OK\",\"Flags\":" + authData[32] +
            ",\"AuthDataB64\":\"" + Convert.ToBase64String(authData) + "\",\"ClientDataJSONB64\":\"" + Convert.ToBase64String(clientJson) +
            "\",\"SignatureB64\":\"" + Convert.ToBase64String(sig) + "\",\"CredentialIdB64\":\"" + Convert.ToBase64String(usedCred) + "\"" + prf + "}");
        Native.WebAuthNFreeAssertion(pAs); FreeAll();
        return 0;
    }

    static int Usage()
    {
        Console.Error.WriteLine("usage: svfido version | create <rpId> <uv> <cross|platform> <keyName> [excludeCredIdsCsv|-] | signhash <rpId> <credIdsCsv> <uv> <challengeHex64> [cross|platform] | prfsign <rpId> <credIdsCsv> <uv> <challengeHex64> <saltHex64> [cross|platform] | delete <credIdB64>");
        return 1;
    }

    static int Main(string[] args)
    {
        try
        {
            if (args.Length == 1 && args[0] == "version")
            {
                Console.WriteLine("{\"Status\":\"OK\",\"Helper\":\"svfido\",\"HelperVersion\":\"" + HelperVersion + "\",\"ApiVersion\":" + Native.WebAuthNGetApiVersionNumber() + "}");
                return 0;
            }
            if ((args.Length == 5 || args.Length == 6) && args[0] == "create" && UvOk(args[2]) && AttachOk(args[3]))
                return Create(args[1], args[2], args[3], args[4], args.Length == 6 ? args[5] : null);
            if ((args.Length == 5 || args.Length == 6) && args[0] == "signhash" && UvOk(args[3]) && args[4].Length == 64 &&
                (args.Length == 5 || AttachOk(args[5])))
                return SignHash(args[1], args[2], args[3], args[4], args.Length == 6 ? args[5] : "cross");
            if ((args.Length == 6 || args.Length == 7) && args[0] == "prfsign" && UvOk(args[3]) && args[4].Length == 64 && args[5].Length == 64 &&
                (args.Length == 6 || AttachOk(args[6])))
                return Assert(args[1], args[2], args[3], args[4], args[5], args.Length == 7 ? args[6] : "cross");
            if (args.Length == 2 && args[0] == "delete")
            {
                var id = Convert.FromBase64String(args[1]);
                int hr = Native.WebAuthNDeletePlatformCredential((uint)id.Length, id);
                Console.WriteLine(hr == 0 ? "{\"Status\":\"OK\",\"Deleted\":true}" : Err(hr));
                return hr == 0 ? 0 : 2;
            }
            return Usage();
        }
        catch (Exception ex) { Console.WriteLine("{\"Status\":\"Exception\",\"Message\":\"" + Esc(ex.Message) + "\"}"); return 3; }
    }
}
