// Copyright (c) .NET Foundation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.

#include "stdafx.h"
#include "filewatcher.h"
#include "AppOfflineTrackingApplication.h"
#include "fakeclasses.h"

class FileWatcherTests : public testing::Test
{
protected:
    void SetUp() override
    {
        EXPECT_CALL(m_mockHttpApplication, GetApplicationPhysicalPath())
            .WillRepeatedly(testing::Return(m_applicationPath.c_str()));
        EXPECT_CALL(m_mockHttpApplication, GetApplicationId())
            .WillRepeatedly(testing::Return(L"/TestApp"));
        EXPECT_CALL(m_mockHttpApplication, GetAppConfigPath())
            .WillRepeatedly(testing::Return(L"/TestApp/web.config"));
    }

    MockHttpApplication m_mockHttpApplication;
    std::wstring m_applicationPath = L"C:\\TestApp";
};

TEST_F(FileWatcherTests, HandleChangeCompletion_AppOfflineExactMatch_IsDetected)
{
    AppOfflineTrackingApplication* pApplication = new MockAppOfflineTrackingApplication(m_mockHttpApplication);
    FILE_WATCHER watcher;

#if defined(ANCM_TESTING)
    HRESULT hr = watcher.TEST_SetNotificationBuffer(
        L"app_offline.htm",
        L"app_offline.htm",
        pApplication);
    ASSERT_TRUE(SUCCEEDED(hr));

    hr = watcher.HandleChangeCompletion(
        static_cast<DWORD>(FIELD_OFFSET(FILE_NOTIFY_INFORMATION, FileName) + (wcslen(L"app_offline.htm") * sizeof(WCHAR))));
    ASSERT_TRUE(SUCCEEDED(hr));

    EXPECT_TRUE(pApplication->m_detectedAppOffline);
#else
    GTEST_SKIP() << "ANCM_TESTING is required for this test.";
#endif

    pApplication->DereferenceApplication();
}

TEST_F(FileWatcherTests, HandleChangeCompletion_AppOfflinePrefix_IsIgnored)
{
    AppOfflineTrackingApplication* pApplication = new MockAppOfflineTrackingApplication(m_mockHttpApplication);
    FILE_WATCHER watcher;

#if defined(ANCM_TESTING)
    HRESULT hr = watcher.TEST_SetNotificationBuffer(
        L"app_offline.htm",
        L"app_o",
        pApplication);
    ASSERT_TRUE(SUCCEEDED(hr));

    hr = watcher.HandleChangeCompletion(
        static_cast<DWORD>(FIELD_OFFSET(FILE_NOTIFY_INFORMATION, FileName) + (wcslen(L"app_o") * sizeof(WCHAR))));
    ASSERT_TRUE(SUCCEEDED(hr));

    EXPECT_FALSE(pApplication->m_detectedAppOffline);
#else
    GTEST_SKIP() << "ANCM_TESTING is required for this test.";
#endif

    pApplication->DereferenceApplication();
}
