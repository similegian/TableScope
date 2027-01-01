import { Component, input } from '@angular/core';

import { FormatTableCellPipe } from '../../shared/pipes/format-table-cell.pipe';
import type { IndexSection } from './monitor-table.types';

// The indexes of an expanded table, in a row of their own below it
@Component({
  selector: 'tr[app-index-rows]',
  imports: [FormatTableCellPipe],
  template: `
    <td class="index-section" colspan="6">
      @if (section().message; as message) {
        <p class="index-section__text">{{ message }}</p>
      } @else {
        <table class="index-table">
          <caption class="sr-only">Indexes of {{ tableName() }}</caption>
          <thead>
            <tr>
              <th scope="col">Index</th>
              <th scope="col" class="index-table__reads">Reads</th>
              <th scope="col">Fields</th>
            </tr>
          </thead>
          <tbody>
            @for (index of section().rows; track index.index_name) {
              <tr>
                <th scope="row">
                  {{ index.index_name }}
                  @if (index.primary) {
                    &ngsp;<span aria-hidden="true" title="Primary">(p)</span><span class="sr-only">, primary</span>
                  }
                  @if (index.unique) {
                    &ngsp;<span aria-hidden="true" title="Unique">(u)</span><span class="sr-only">, unique</span>
                  }
                </th>
                @if (index.counted === false) {
                  <td class="index-table__reads index-table__not-counted">not counted</td>
                } @else {
                  <td class="index-table__reads">{{ index.reads === null ? '…' : (index.reads | formatTableCell) }}</td>
                }
                <td>{{ index.fields?.join(', ') }}</td>
              </tr>
            }
          </tbody>
        </table>
      }
      @if (section().notCounted > 0) {
        <p class="index-section__text">
          The database does not count {{ section().notCounted }} of the indexes of this table. In OpenEdge,
          <code>-indexrangesize</code> and <code>-userindexrangesize</code> set how many it counts.
        </p>
      }
    </td>
  `,
  host: {
    class: 'activity-table__indexes'
  }
})
export class IndexRowsComponent {
  readonly tableName = input.required<string>();
  readonly section = input.required<IndexSection>();
}
