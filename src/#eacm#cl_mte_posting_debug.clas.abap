CLASS /eacm/cl_mte_posting_debug DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
ENDCLASS.


CLASS /eacm/cl_mte_posting_debug IMPLEMENTATION.

  METHOD if_oo_adt_classrun~main.
    " Eseguire in ADT con F9 (ABAP Application Console).
    " Impostare un breakpoint sulla chiamata seguente o in RUN_PENDING.
    " ATTENZIONE: contabilizzazione reale, non simulazione.
    " Lo stesso lock globale impedisce la sovrapposizione con il job.
    " Prepara al massimo una selezione MTE_REQ e processa una richiesta I/W.
    out->write( `Avvio worker MTE: massimo una selezione da preparare e un documento da contabilizzare.` ).

    TRY.
        NEW /eacm/cl_mte_posting_worker( )->run_pending(
          EXPORTING iv_max_requests = 1
          IMPORTING ev_already_running = DATA(lv_already_running)
                    ev_message = DATA(lv_worker_message) ).
      CATCH cx_apj_rt_content INTO DATA(lx_job).
        out->write( lx_job->get_text( ) ).
        RETURN.
    ENDTRY.

    IF lv_already_running = abap_true.
      out->write( lv_worker_message ).
      RETURN.
    ENDIF.
    out->write( `Worker terminato. Verificare /EACM/MTE_REQ e /EACM/JOB_MTE.` ).
    out->write( `La preparazione puo creare piu documenti: quelli rimanenti richiedono un job successivo.` ).
  ENDMETHOD.
ENDCLASS.

