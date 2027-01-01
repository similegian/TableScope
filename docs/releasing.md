# Making a release

1. [Change the version](../frontend/angular/README.md#change-the-version) in a pull request, and merge it.
2. Push a tag with the same version from `main`:

   ```bash
   git switch main
   git pull
   git tag v1.2.3
   git push origin v1.2.3
   ```

   GitHub Actions runs the checks, builds the three zips with [`package-release.sh`](../scripts/package-release.sh) and creates a draft on
   the [releases page](https://github.com/similegian/TableScope/releases). Only people who can edit the repository see it there.
3. Install the PASOE zip from the draft on a new instance, as in [Deploying on PASOE](deploy-pasoe.md), and try the app. Build the
   Windows app from the other zip, as in [its guide](../frontend/oenetgui/README.md), and try it with that instance and with a database
   of its own. Install the Java zip as in [Installing the Java server](install-java.md), and try it with OpenEdge and PostgreSQL.
4. Replace the generated notes with short ones: what is new for users, how to install it, and what to watch out for.
5. Publish the draft. Versions below 1.0 are marked as pre-releases.

If something is wrong with the draft, delete it and the tag, fix the problem, and push the tag again. After publishing, use a new
version instead.
