About eigen-feedstock
=====================

Feedstock license: [BSD-3-Clause](https://github.com/Thundereal/eigen-feedstock/blob/main/LICENSE.txt)

Home: https://libeigen.gitlab.io/

Package license: MPL-2.0

Summary: C++ template library for linear algebra

Current build status
====================


<table><tr>
    <td>GitHub Actions</td>
    <td>
      <a href="https://github.com/Thundereal/eigen-feedstock/actions/workflows/conda-build.yml">
        <img src="https://github.com/Thundereal/eigen-feedstock/actions/workflows/conda-build.yml/badge.svg?event=push&branch=main">
      </a>
    </td>
  </tr>
</table>

Current release info
====================

| Name | Downloads | Version | Platforms |
| --- | --- | --- | --- |
| [![Conda Recipe](https://img.shields.io/badge/recipe-eigen-green.svg)](https://anaconda.org/realthunder/eigen) | [![Conda Downloads](https://img.shields.io/conda/dn/realthunder/eigen.svg)](https://anaconda.org/realthunder/eigen) | [![Conda Version](https://img.shields.io/conda/vn/realthunder/eigen.svg)](https://anaconda.org/realthunder/eigen) | [![Conda Platforms](https://img.shields.io/conda/pn/realthunder/eigen.svg)](https://anaconda.org/realthunder/eigen) |
| [![Conda Recipe](https://img.shields.io/badge/recipe-eigen--abi-green.svg)](https://anaconda.org/realthunder/eigen-abi) | [![Conda Downloads](https://img.shields.io/conda/dn/realthunder/eigen-abi.svg)](https://anaconda.org/realthunder/eigen-abi) | [![Conda Version](https://img.shields.io/conda/vn/realthunder/eigen-abi.svg)](https://anaconda.org/realthunder/eigen-abi) | [![Conda Platforms](https://img.shields.io/conda/pn/realthunder/eigen-abi.svg)](https://anaconda.org/realthunder/eigen-abi) |
| [![Conda Recipe](https://img.shields.io/badge/recipe-eigen--abi--devel-green.svg)](https://anaconda.org/realthunder/eigen-abi-devel) | [![Conda Downloads](https://img.shields.io/conda/dn/realthunder/eigen-abi-devel.svg)](https://anaconda.org/realthunder/eigen-abi-devel) | [![Conda Version](https://img.shields.io/conda/vn/realthunder/eigen-abi-devel.svg)](https://anaconda.org/realthunder/eigen-abi-devel) | [![Conda Platforms](https://img.shields.io/conda/pn/realthunder/eigen-abi-devel.svg)](https://anaconda.org/realthunder/eigen-abi-devel) |

Installing eigen
================

Installing `eigen` from the `realthunder` channel can be achieved by adding `realthunder` to your channels with:

```
conda config --add channels realthunder
conda config --set channel_priority strict
```

How to use
----------

<details>
<summary>With conda</summary>

```
conda install eigen eigen-abi eigen-abi-devel
```

</details>

<details>
<summary>With mamba</summary>

```
mamba install eigen eigen-abi eigen-abi-devel
```

</details>

<details>
<summary>With pixi</summary>

```
# for adding to your local project
pixi add eigen eigen-abi eigen-abi-devel
# for installing globally
pixi global install eigen eigen-abi eigen-abi-devel
```

</details>

Search package versions
-----------------------

It is possible to list all of the versions of `eigen` available on your platform:

<details>
<summary>With conda</summary>

```
conda search eigen --channel realthunder
```

</details>

<details>
<summary>With mamba</summary>

```
mamba search eigen --channel realthunder
```

</details>

<details>
<summary>With pixi</summary>

```
pixi search eigen --channel realthunder
```

</details>

<details>
<summary>With mamba repoquery, which may provide more information</summary>

```
# Search all versions available on your platform:
mamba repoquery search eigen --channel realthunder

# List packages depending on `eigen`:
mamba repoquery whoneeds eigen --channel realthunder

# List dependencies of `eigen`:
mamba repoquery depends eigen --channel realthunder
```

</details>




Updating eigen-feedstock
========================

If you would like to improve the eigen recipe or build a new
package version, please fork this repository and submit a PR. Upon submission,
your changes will be run on the appropriate platforms to give the reviewer an
opportunity to confirm that the changes result in a successful build. Once
merged, the recipe will be re-built and uploaded automatically to the
`realthunder` channel, whereupon the built conda packages will be available for
everybody to install and use from the `realthunder` channel.
Note that all branches in the Thundereal/eigen-feedstock are
immediately built and any created packages are uploaded, so PRs should be based
on branches in forks, and branches in the main repository should only be used to
build distinct package versions.

In order to produce a uniquely identifiable distribution:
 * If the version of a package **is not** being increased, please add or increase
   the [``build/number``](https://docs.conda.io/projects/conda-build/en/latest/resources/define-metadata.html#build-number-and-string).
 * If the version of a package **is** being increased, please remember to return
   the [``build/number``](https://docs.conda.io/projects/conda-build/en/latest/resources/define-metadata.html#build-number-and-string)
   back to 0.

Feedstock Maintainers
=====================

* [@jakirkham](https://github.com/jakirkham/)
* [@jschueller](https://github.com/jschueller/)
* [@patricksnape](https://github.com/patricksnape/)
* [@seanyen](https://github.com/seanyen/)
* [@traversaro](https://github.com/traversaro/)

