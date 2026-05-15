#!/usr/bin/env bash

set -euo pipefail

out=$(./ci/build-redhat-image.sh package-rpm --version 3.16.0 --dry-run 2>&1 || true)
if ! echo "$out" | grep -F 'make package type=rpm app=apisix version=3.16.0 checkout=release/3.16.0 image_base=ubi image_tag=8.6 local_code_path=./apisix' > /dev/null; then
    echo "failed: package-rpm should reuse the redhat rpm build command"
    echo "$out"
    exit 1
fi

echo "passed: package-rpm reuses the redhat rpm build command"

out=$(./ci/build-redhat-image.sh print-dockerfile --version 3.16.0 2>&1 || true)
if ! echo "$out" | grep -F 'FROM registry.access.redhat.com/ubi8/ubi:8.6' > /dev/null; then
    echo "failed: print-dockerfile should use ubi8.6 as the base image"
    echo "$out"
    exit 1
fi

if ! echo "$out" | grep -F 'COPY apisix-3.16.0-0.ubi8.6.x86_64.rpm /tmp/apisix.rpm' > /dev/null; then
    echo "failed: print-dockerfile should copy the release rpm into the image"
    echo "$out"
    exit 1
fi

if ! echo "$out" | grep -F 'CMD ["apisix", "start"]' > /dev/null; then
    echo "failed: print-dockerfile should start apisix by default"
    echo "$out"
    exit 1
fi

echo "passed: print-dockerfile emits the expected runtime Dockerfile"

out=$(./ci/build-redhat-image.sh build-image --version 3.16.0 --image prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat-gl --rpm-path /tmp/apisix-3.16.0-0.ubi8.6.x86_64.rpm --dry-run 2>&1 || true)
if ! echo "$out" | grep -F 'docker build -f ' > /dev/null; then
    echo "failed: build-image should invoke docker build"
    echo "$out"
    exit 1
fi

if ! echo "$out" | grep -F -- '-t "prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat-gl"' > /dev/null; then
    echo "failed: build-image should tag the requested image"
    echo "$out"
    exit 1
fi

if ! echo "$out" | grep -F 'cp "/tmp/apisix-3.16.0-0.ubi8.6.x86_64.rpm" ' > /dev/null; then
    echo "failed: build-image should stage the provided rpm into the docker build context"
    echo "$out"
    exit 1
fi

echo "passed: build-image emits the expected docker build commands"

out=$(./ci/build-redhat-image.sh build-image --version 3.16.0 --image prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat --rpm-path /tmp/apisix-3.16.0-0.ubi8.6.x86_64.rpm --dry-run 2>&1 || true)
if ! echo "$out" | grep -F 'image tag must end with -gl' > /dev/null; then
    echo "failed: build-image should reject image tags without the -gl suffix"
    echo "$out"
    exit 1
fi

echo "passed: build-image rejects image tags without the -gl suffix"

out=$(./ci/build-redhat-image.sh push-image --image prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat-gl --dry-run 2>&1 || true)
if ! echo "$out" | grep -F 'docker push "prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat-gl"' > /dev/null; then
    echo "failed: push-image should push the requested image"
    echo "$out"
    exit 1
fi

echo "passed: push-image emits the expected docker push command"

out=$(./ci/build-redhat-image.sh all --version 3.16.0 --image prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat-gl --rpm-path /tmp/apisix-3.16.0-0.ubi8.6.x86_64.rpm --dry-run 2>&1 || true)
if ! echo "$out" | grep -F 'make package type=rpm app=apisix version=3.16.0 checkout=release/3.16.0 image_base=ubi image_tag=8.6 local_code_path=./apisix' > /dev/null; then
    echo "failed: all should include the rpm package command"
    echo "$out"
    exit 1
fi

if ! echo "$out" | grep -F 'docker build -f ' > /dev/null; then
    echo "failed: all should include the docker build command"
    echo "$out"
    exit 1
fi

if ! echo "$out" | grep -F 'docker push "prd-acr-registry.cn-shanghai.cr.aliyuncs.com/glyun/apache-apisix:3.16.0-redhat-gl"' > /dev/null; then
    echo "failed: all should include the docker push command"
    echo "$out"
    exit 1
fi

echo "passed: all emits the expected end-to-end command chain"
