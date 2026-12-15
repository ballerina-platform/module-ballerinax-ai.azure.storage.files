// Copyright (c) 2026, WSO2 LLC. (http://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.

import ballerina/ai;
import ballerina/test;
import ballerinax/azure_storage_service.files;

// `newFileClient` is replaced only in the test that stubs it, so the loader can be driven against
// a fake connector client. Every other test gets the real function.
@test:Mock {functionName: "newFileClient"}
test:MockFunction newFileClientMock = new;

@test:BeforeSuite
function restoreNewFileClient() {
    test:when(newFileClientMock).callOriginal();
}

// ---- a missing share is reported as a missing share ----------------------------

// What the connector returns for a share that does not exist: every download is a 404 with
// `ShareNotFound`, and a listing looks empty because it never reads the status.
@test:Config {after: restoreNewFileClient}
function testLoadReportsAMissingShareForEveryKindOfPath() returns error? {
    files:FileClient fakeClient = test:mock(files:FileClient);
    files:NotFoundError shareNotFound = error("Resource not found.",
        httpStatus = 404, errorCode = "ShareNotFound", message = "The specified share does not exist.");
    test:prepare(fakeClient).when("getFileAsByteArray").thenReturn(shareNotFound);
    test:prepare(fakeClient).when("getFileList")
        .thenReturn(error files:ProcessingError("No files found in received azure response"));
    test:when(newFileClientMock).thenReturn(fakeClient);

    // A file-looking path is also tried as a directory, which used to hide the missing share.
    foreach string path in ["report.v2.pdf", "docs/a.pdf", "reports", "/"] {
        TextDataLoader loader = check new ({
            accountName: "contosostorage",
            accessKeyOrSAS: "sv=2022-11-02&ss=f&srt=co&sp=rl&sig=abc",
            authorizationMethod: files:SAS
        }, [{share: "no-such-share", paths: [path]}]);
        ai:Document[]|ai:Document|ai:Error result = loader.load();
        if result !is ai:Error {
            test:assertFail(string `Loading '${path}' from a missing share fails`);
        }
        test:assertTrue(result.message().includes("Share 'no-such-share' does not exist"),
            string `${path}: ${result.message()}`);
    }
}
