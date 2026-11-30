// Copyright (c) .NET Foundation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.


#pragma once

#include <Windows.h>
#include <functional>
#include "iapplication.h"
#include "HandleWrapper.h"
#include "Environment.h"
#include <sttimer.h>

#define FILE_WATCHER_SHUTDOWN_KEY           (ULONG_PTR)(-1)
#define FILE_WATCHER_ENTRY_BUFFER_SIZE      4096
#define FILE_NOTIFY_VALID_MASK              0x00000fff

class AppOfflineTrackingApplication;

class FILE_WATCHER{
public:

    FILE_WATCHER();

    ~FILE_WATCHER();

    void WaitForWatcherThreadExit();

    HRESULT Create(
        _In_ PCWSTR                  pszDirectoryToMonitor,
        _In_ PCWSTR                  pszFileNameToMonitor,
        _In_ const std::wstring&            shadowCopyPath,
        _In_ AppOfflineTrackingApplication *pApplication,
        _In_ DWORD                   shutdownTimeout
    );

    static
    DWORD
    WINAPI ChangeNotificationThread(LPVOID);

    static
    DWORD
    WINAPI RunNotificationCallback(LPVOID);

    static
    VOID
    WINAPI TimerCallback(_In_ PTP_CALLBACK_INSTANCE Instance,
        _In_ PVOID Context,
        _In_ PTP_TIMER Timer);

    static DWORD WINAPI CopyAndShutdown(FILE_WATCHER* watcher);

    HRESULT HandleChangeCompletion(_In_ DWORD bytesTransferred);

#if defined(ANCM_TESTING)
    HRESULT TEST_SetNotificationBuffer(
        _In_ PCWSTR pszFileNameToMonitor,
        _In_ PCWSTR pszNotificationFileName,
        _In_ AppOfflineTrackingApplication* pApplication)
    {
        if (pszFileNameToMonitor == nullptr || pszNotificationFileName == nullptr || pApplication == nullptr)
        {
            return E_INVALIDARG;
        }

        _pApplication = ReferenceApplication(pApplication);

        HRESULT hr = _strFileName.Copy(pszFileNameToMonitor);
        if (FAILED(hr))
        {
            return hr;
        }

        const DWORD fileNameLength = static_cast<DWORD>(wcslen(pszNotificationFileName) * sizeof(WCHAR));
        const DWORD requiredSize = FIELD_OFFSET(FILE_NOTIFY_INFORMATION, FileName) + fileNameLength;
        if (!_buffDirectoryChanges.Resize(requiredSize))
        {
            return HRESULT_FROM_WIN32(GetLastError());
        }

        auto pNotificationInfo = reinterpret_cast<FILE_NOTIFY_INFORMATION*>(_buffDirectoryChanges.QueryPtr());
        memset(pNotificationInfo, 0, requiredSize);
        pNotificationInfo->NextEntryOffset = 0;
        pNotificationInfo->Action = FILE_ACTION_MODIFIED;
        pNotificationInfo->FileNameLength = fileNameLength;
        memcpy(pNotificationInfo->FileName, pszNotificationFileName, fileNameLength);

        return S_OK;
    }
#endif

    HRESULT Monitor();
    void StopMonitor();

private:
    HandleWrapper<NullHandleTraits>               m_hCompletionPort;
    HandleWrapper<NullHandleTraits>               m_hChangeNotificationThread;
    HandleWrapper<NullHandleTraits>               _hDirectory;
    HandleWrapper<NullHandleTraits>               m_pDoneCopyEvent;
    std::atomic_bool        m_fThreadExit;
    STTIMER                 m_Timer;
    SRWLOCK                 m_copyLock{};
    BOOL                    m_copied;

    BUFFER                  _buffDirectoryChanges;
    STRU                    _strFileName;
    STRU                    _strDirectoryName;
    STRU                    _strFullName;
    LONG                    _lStopMonitorCalled {};
    bool                    m_fShadowCopyEnabled;
    std::wstring            m_shadowCopyPath;
    DWORD                   m_shutdownTimeout;
    OVERLAPPED              _overlapped;
    std::unique_ptr<AppOfflineTrackingApplication, IAPPLICATION_DELETER> _pApplication;
    bool                    m_fRudeThreadTermination;
};
