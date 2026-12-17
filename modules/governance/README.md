# governance deployment

Use the [operator guide](../../DEPLOY.md) for options, prerequisites, tests and removal. This module inherits AzureRM from the root. The root supplies ctx from the region, profile and environment. Pass component settings through TF_VAR_options.

```bash
bash lz.sh dev lab governance plan
```
