CLASS /eacm/cl_mde_lock_check DEFINITION
  PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.

CLASS /eacm/cl_mde_lock_check IMPLEMENTATION.
  METHOD if_oo_adt_classrun~main.
    "Diagnostica del solo lock, in una sessione dedicata.
    "Nessuna lettura della coda e nessuna chiamata contabile.
    DATA(lo_guard) = NEW /eacm/cl_posting_run_lock( 'MDE' ).
    TRY.
        IF lo_guard->acquire( ) = abap_false.
          out->write( 'Elaborazione MDE gia in corso: lock non acquisito.' ).
          RETURN.
        ENDIF.
        out->write( 'Lock MDE acquisito.' ).
        COMMIT WORK AND WAIT.
        "CHECKPOINT 1: mettere un breakpoint sulla riga OUT->WRITE seguente.
        out->write( 'Checkpoint 1: lock mantenuto dopo COMMIT.' ).
        ROLLBACK WORK.
        "CHECKPOINT 2: mettere un breakpoint sulla riga OUT->WRITE seguente.
        out->write( 'Checkpoint 2: lock mantenuto dopo ROLLBACK.' ).
        lo_guard->release( ).
        out->write( 'Lock MDE rilasciato. Verifica terminata senza contabilizzazioni.' ).
      CATCH /eacm/cx_eacm_posting INTO DATA(lx_error).
        out->write( lx_error->get_text( ) ).
        TRY.
            lo_guard->release( ).
          CATCH /eacm/cx_eacm_posting INTO DATA(lx_release).
            out->write( lx_release->get_text( ) ).
        ENDTRY.
    ENDTRY.
  ENDMETHOD.
ENDCLASS.

